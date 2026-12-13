import Foundation

public actor TelemetryEngine {
    private let cpuProvider: CPUProvider
    private let memoryProvider: MemoryProvider
    private let gpuProvider: GPUProvider
    private let networkProvider: NetworkProvider
    private let diskProvider: DiskProvider
    private let batteryProvider: BatteryProvider
    private let systemProvider: SystemStatusProvider
    private let processProvider: TopProcessProvider

    private var customProviders: [any CustomMetricProvider] = []
    private let historyCapacity: Int
    private let logCapacity: Int
    private var cpuHistory: [Double] = []
    private var gpuHistory: [Double] = []
    private var memoryHistory: [Double] = []
    private var memoryActivityHistory: [Double] = []
    private var netDownHistory: [Double] = []
    private var netUpHistory: [Double] = []
    private var diskIOHistory: [Double] = []
    private var telemetryLog: [String] = []
    private var logEntries: [TelemetryLogEntry] = []
    private var sampleSequence: UInt64 = 0
    private var logSequence: UInt64 = 0
    private var lastThermalState: String = "NOMINAL"
    private var lastTopProcessName: String?

    public init(historyCapacity: Int = 60, logCapacity: Int = 18) {
        self.cpuProvider = CPUProvider()
        self.memoryProvider = MemoryProvider()
        self.gpuProvider = GPUProvider()
        self.networkProvider = NetworkProvider()
        self.diskProvider = DiskProvider()
        self.batteryProvider = BatteryProvider()
        self.systemProvider = SystemStatusProvider()
        self.processProvider = TopProcessProvider(limit: 14, minInterval: 1.5)
        self.historyCapacity = max(5, historyCapacity)
        self.logCapacity = max(6, logCapacity)
    }

    public func registerCustomProvider(_ provider: any CustomMetricProvider) {
        customProviders.removeAll { $0.identifier == provider.identifier }
        customProviders.append(provider)
    }

    public func unregisterCustomProvider(identifier: String) {
        customProviders.removeAll { $0.identifier == identifier }
    }

    /// 背面省エネ時にメニューバーのCPU表示だけを超低負荷で更新するための軽量サンプリング
    public func sampleCPUUsageOnly() async -> Double {
        await cpuProvider.sample().totalUsage
    }

    public func collectSnapshot() async -> TelemetrySnapshot {
        async let cpuTask = cpuProvider.sample()
        async let memTask = memoryProvider.sample()
        async let gpuTask = gpuProvider.sample()
        async let netTask = networkProvider.sample()
        async let diskTask = diskProvider.sample()
        async let batTask = batteryProvider.sample()
        async let sysTask = systemProvider.sample()
        async let procTask = processProvider.sample()

        let cpu = await cpuTask
        let mem = await memTask
        let gpu = await gpuTask
        let net = await netTask
        let disk = await diskTask
        let bat = await batTask
        let rawSys = await sysTask
        let procResult = await procTask

        let sys = SystemStatusMetrics(
            hostName: rawSys.hostName,
            osVersion: rawSys.osVersion,
            uptimeSeconds: rawSys.uptimeSeconds,
            loadAvg1m: rawSys.loadAvg1m,
            loadAvg5m: rawSys.loadAvg5m,
            loadAvg15m: rawSys.loadAvg15m,
            thermalState: rawSys.thermalState,
            isThermalElevated: rawSys.isThermalElevated,
            chipName: rawSys.chipName,
            architecture: rawSys.architecture,
            totalProcessCount: procResult.totalProcessCount,
            totalThreadCount: procResult.totalThreadCount
        )
        let procs = procResult.topProcesses

        var customResults: [CustomMetric] = []
        for provider in customProviders {
            let items = await provider.sampleCustomMetrics()
            customResults.append(contentsOf: items)
        }

        appendClamped(&cpuHistory, value: cpu.totalUsage)
        appendClamped(&gpuHistory, value: gpu.available ? gpu.usagePercent : 0)
        appendClamped(&memoryHistory, value: mem.usagePercent)
        // VM Page Faults/s を対数スケールで0-100へ正規化（100/s〜200,000/sが生き生きと脈打つ）
        appendClamped(&memoryActivityHistory, value: normalizeThroughput(mem.faultsPerSec + mem.pageInsPerSec * 4.0 + mem.pageOutsPerSec * 8.0, minLog: 2.0, spanLog: 3.4))

        // ネットワーク速度は対数スケール寄りに0-100へ正規化（10KB/s〜20MB/sが綺麗に見える）
        appendClamped(&netDownHistory, value: normalizeThroughput(net.downloadBytesPerSec, minLog: 2.0, spanLog: 5.5))
        appendClamped(&netUpHistory, value: normalizeThroughput(net.uploadBytesPerSec, minLog: 2.0, spanLog: 5.5))
        // ディスクI/O速度も対数スケールで0-100へ正規化（10KB/s〜1GB/s）
        appendClamped(&diskIOHistory, value: normalizeThroughput(disk.totalThroughputBytesPerSec, minLog: 3.0, spanLog: 6.0))

        sampleSequence &+= 1
        let now = Date()
        let topProc = procs.first
        let topName = topProc?.name ?? "IDLE"

        // イベント／警告検知ログを優先挿入
        if sys.thermalState != lastThermalState {
            let sev: TelemetryLogSeverity = sys.isThermalElevated ? .warning : .event
            appendLog(
                severity: sev,
                timestamp: now,
                message: "THERMAL STATE SHIFT \(lastThermalState) -> \(sys.thermalState)"
            )
            lastThermalState = sys.thermalState
        }

        if cpu.totalUsage >= 85.0 {
            appendLog(
                severity: .warning,
                timestamp: now,
                message: String(format: "CPU SPIKE DETECTED %05.1f%% [TOP:%@ %.0f%%]", cpu.totalUsage, topName, topProc?.cpuPercent ?? 0)
            )
        } else if mem.usagePercent >= 88.0 {
            appendLog(
                severity: .warning,
                timestamp: now,
                message: String(format: "MEM PRESSURE HIGH %04.1f%% [SWAP:%.2fG]", mem.usagePercent, mem.swapUsedGB)
            )
        } else if disk.totalThroughputBytesPerSec >= 150_000_000 {
            appendLog(
                severity: .event,
                timestamp: now,
                message: String(format: "NVME BURST R:%@ W:%@ [%.0f IOPS]", DiskMetrics.formatRate(disk.readBytesPerSec), DiskMetrics.formatRate(disk.writeBytesPerSec), disk.totalIOPS)
            )
        } else if let topProc, topProc.cpuPercent >= 35.0, topProc.name != lastTopProcessName {
            appendLog(
                severity: .event,
                timestamp: now,
                message: String(format: "HOT PROC PID:%d %@ [CPU:%04.1f%% RSS:%.0fM]", topProc.pid, topProc.name, topProc.cpuPercent, topProc.memoryMB)
            )
            lastTopProcessName = topProc.name
        }

        let logLine = String(
            format: "#%04llu  CPU:%05.1f%%  GPU:%04.1f%%  MEM:%04.1f%%  IO:%@  RX:%@  PRC:%d  TOP:%@",
            sampleSequence % 10000,
            cpu.totalUsage,
            gpu.available ? gpu.usagePercent : 0,
            mem.usagePercent,
            DiskMetrics.formatRate(disk.totalThroughputBytesPerSec),
            NetworkMetrics.formatRate(net.downloadBytesPerSec),
            sys.totalProcessCount,
            topName
        )
        appendLog(severity: .info, timestamp: now, message: logLine)

        let packet = TelemetrySnapshot.encodeTelemetryPacket(
            frameSequence: sampleSequence,
            cpu: cpu,
            memory: mem,
            gpu: gpu,
            network: net,
            disk: disk,
            battery: bat,
            system: sys
        )

        return TelemetrySnapshot(
            timestamp: now,
            frameSequence: sampleSequence,
            cpu: cpu,
            memory: mem,
            gpu: gpu,
            network: net,
            disk: disk,
            battery: bat,
            system: sys,
            topProcesses: procs,
            cpuHistory: cpuHistory,
            gpuHistory: gpuHistory,
            memoryHistory: memoryHistory,
            memoryActivityHistory: memoryActivityHistory,
            netDownHistory: netDownHistory,
            netUpHistory: netUpHistory,
            diskIOHistory: diskIOHistory,
            telemetryLog: telemetryLog,
            logEntries: logEntries,
            customMetrics: customResults,
            hexTelemetryLine: packet.hexLine,
            crc16Hex: packet.crc16Hex
        )
    }

    private func appendLog(severity: TelemetryLogSeverity, timestamp: Date, message: String) {
        logSequence &+= 1
        let entry = TelemetryLogEntry(
            id: logSequence,
            timestamp: timestamp,
            severity: severity,
            message: message
        )
        logEntries.append(entry)
        if logEntries.count > logCapacity {
            logEntries.removeFirst(logEntries.count - logCapacity)
        }

        let prefix = severity == .info ? "" : "[\(severity.rawValue)] "
        telemetryLog.append(prefix + message)
        if telemetryLog.count > logCapacity {
            telemetryLog.removeFirst(telemetryLog.count - logCapacity)
        }
    }

    private func appendClamped(_ buffer: inout [Double], value: Double) {
        let clamped = min(100, max(0, value))
        if buffer.isEmpty {
            // 初回から固定長（historyCapacity）で確保し、起動直後から1サンプルあたりの横幅を完全固定する
            buffer = Array(repeating: 0.0, count: max(1, historyCapacity - 1))
            buffer.append(clamped)
            return
        }
        buffer.append(clamped)
        if buffer.count > historyCapacity {
            buffer.removeFirst(buffer.count - historyCapacity)
        }
    }

    private func normalizeThroughput(_ bytesPerSec: Double, minLog: Double, spanLog: Double) -> Double {
        guard bytesPerSec > 1 else { return 0 }
        let logVal = log10(bytesPerSec)
        return min(100, max(0, ((logVal - minLog) / spanLog) * 100.0))
    }
}
