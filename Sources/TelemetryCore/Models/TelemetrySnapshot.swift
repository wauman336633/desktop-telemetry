import Foundation

public struct CPUMetrics: Sendable, Equatable {
    public let totalUsage: Double
    public let userUsage: Double
    public let systemUsage: Double
    public let idleUsage: Double
    public let coreUsages: [Double]
    public let performanceCoreCount: Int
    public let efficiencyCoreCount: Int

    public init(
        totalUsage: Double,
        userUsage: Double = 0,
        systemUsage: Double = 0,
        idleUsage: Double = 100,
        coreUsages: [Double],
        performanceCoreCount: Int = 0,
        efficiencyCoreCount: Int = 0
    ) {
        self.totalUsage = totalUsage
        self.userUsage = userUsage
        self.systemUsage = systemUsage
        self.idleUsage = idleUsage
        self.coreUsages = coreUsages
        self.performanceCoreCount = performanceCoreCount
        self.efficiencyCoreCount = efficiencyCoreCount
    }

    public var coreTopologyLabel: String {
        if performanceCoreCount > 0 && efficiencyCoreCount > 0 {
            return "\(performanceCoreCount)P+\(efficiencyCoreCount)E"
        }
        return "\(max(1, coreUsages.count))C"
    }

    public static let zero = CPUMetrics(totalUsage: 0, coreUsages: [])
}

public struct MemoryMetrics: Sendable, Equatable {
    public let usedBytes: UInt64
    public let totalBytes: UInt64
    public let activeBytes: UInt64
    public let wiredBytes: UInt64
    public let compressedBytes: UInt64
    public let swapUsedBytes: UInt64
    public let swapTotalBytes: UInt64
    public let faultsPerSec: Double
    public let pageInsPerSec: Double
    public let pageOutsPerSec: Double

    public var usagePercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, max(0, (Double(usedBytes) / Double(totalBytes)) * 100.0))
    }

    public var usedGB: Double { Double(usedBytes) / 1_073_741_824.0 }
    public var totalGB: Double { Double(totalBytes) / 1_073_741_824.0 }
    public var activeGB: Double { Double(activeBytes) / 1_073_741_824.0 }
    public var wiredGB: Double { Double(wiredBytes) / 1_073_741_824.0 }
    public var compressedGB: Double { Double(compressedBytes) / 1_073_741_824.0 }
    public var freeGB: Double { max(0, totalGB - usedGB) }
    public var swapUsedGB: Double { Double(swapUsedBytes) / 1_073_741_824.0 }

    public init(
        usedBytes: UInt64,
        totalBytes: UInt64,
        activeBytes: UInt64 = 0,
        wiredBytes: UInt64 = 0,
        compressedBytes: UInt64 = 0,
        swapUsedBytes: UInt64 = 0,
        swapTotalBytes: UInt64 = 0,
        faultsPerSec: Double = 0,
        pageInsPerSec: Double = 0,
        pageOutsPerSec: Double = 0
    ) {
        self.usedBytes = usedBytes
        self.totalBytes = totalBytes
        self.activeBytes = activeBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.swapUsedBytes = swapUsedBytes
        self.swapTotalBytes = swapTotalBytes
        self.faultsPerSec = faultsPerSec
        self.pageInsPerSec = pageInsPerSec
        self.pageOutsPerSec = pageOutsPerSec
    }

    public static let zero = MemoryMetrics(usedBytes: 0, totalBytes: 0)

    public static func formatOpsRate(_ rate: Double) -> String {
        if rate >= 1_000_000 {
            return String(format: "%.1fM/s", rate / 1_000_000)
        } else if rate >= 1_000 {
            return String(format: "%.1fK/s", rate / 1_000)
        } else {
            return String(format: "%.0f/s", max(0, rate))
        }
    }
}

public struct GPUMetrics: Sendable, Equatable {
    public let usagePercent: Double
    public let available: Bool
    public let rendererPercent: Double?
    public let tilerPercent: Double?
    public let inUseMemoryBytes: UInt64
    public let allocatedMemoryBytes: UInt64

    public var inUseMemoryMB: Double { Double(inUseMemoryBytes) / 1_048_576.0 }
    public var allocatedMemoryMB: Double { Double(allocatedMemoryBytes) / 1_048_576.0 }
    public var inUseMemoryGB: Double { Double(inUseMemoryBytes) / 1_073_741_824.0 }
    public var allocatedMemoryGB: Double { Double(allocatedMemoryBytes) / 1_073_741_824.0 }

    public var vramUsagePercent: Double {
        guard allocatedMemoryBytes > 0 else { return 0 }
        return min(100, max(0, (Double(inUseMemoryBytes) / Double(allocatedMemoryBytes)) * 100.0))
    }

    public init(
        usagePercent: Double,
        available: Bool,
        rendererPercent: Double? = nil,
        tilerPercent: Double? = nil,
        inUseMemoryBytes: UInt64 = 0,
        allocatedMemoryBytes: UInt64 = 0
    ) {
        self.usagePercent = usagePercent
        self.available = available
        self.rendererPercent = rendererPercent
        self.tilerPercent = tilerPercent
        self.inUseMemoryBytes = inUseMemoryBytes
        self.allocatedMemoryBytes = allocatedMemoryBytes
    }

    public static let unavailable = GPUMetrics(usagePercent: 0, available: false)

    public static func formatMemory(_ bytes: UInt64) -> String {
        let d = Double(bytes)
        if d >= 1_073_741_824 {
            return String(format: "%.2fG", d / 1_073_741_824.0)
        } else if d >= 1_048_576 {
            return String(format: "%.0fM", d / 1_048_576.0)
        } else {
            return "0M"
        }
    }
}

public struct NetworkMetrics: Sendable, Equatable {
    public let downloadBytesPerSec: Double
    public let uploadBytesPerSec: Double
    public let totalReceivedBytes: UInt64
    public let totalSentBytes: UInt64
    public let activeInterface: String
    public let localIPAddress: String

    public init(
        downloadBytesPerSec: Double,
        uploadBytesPerSec: Double,
        totalReceivedBytes: UInt64 = 0,
        totalSentBytes: UInt64 = 0,
        activeInterface: String = "en0",
        localIPAddress: String = "-"
    ) {
        self.downloadBytesPerSec = downloadBytesPerSec
        self.uploadBytesPerSec = uploadBytesPerSec
        self.totalReceivedBytes = totalReceivedBytes
        self.totalSentBytes = totalSentBytes
        self.activeInterface = activeInterface
        self.localIPAddress = localIPAddress
    }

    public static let zero = NetworkMetrics(downloadBytesPerSec: 0, uploadBytesPerSec: 0)

    public static func formatRate(_ bytesPerSec: Double) -> String {
        if bytesPerSec >= 1_048_576 {
            return String(format: "%.1f MB/s", bytesPerSec / 1_048_576)
        } else if bytesPerSec >= 1_024 {
            return String(format: "%.0f KB/s", bytesPerSec / 1_024)
        } else {
            return String(format: "%.0f B/s", max(0, bytesPerSec))
        }
    }

    public static func formatTotalBytes(_ bytes: UInt64) -> String {
        let d = Double(bytes)
        if d >= 1_073_741_824 {
            return String(format: "%.2f GB", d / 1_073_741_824)
        } else if d >= 1_048_576 {
            return String(format: "%.1f MB", d / 1_048_576)
        } else {
            return String(format: "%.0f KB", d / 1_024)
        }
    }
}

public struct DiskMetrics: Sendable, Equatable {
    public let usedBytes: UInt64
    public let totalBytes: UInt64
    public let readBytesPerSec: Double
    public let writeBytesPerSec: Double
    public let readIOPS: Double
    public let writeIOPS: Double
    public let totalReadBytes: UInt64
    public let totalWriteBytes: UInt64

    public var usagePercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, max(0, (Double(usedBytes) / Double(totalBytes)) * 100.0))
    }

    public var usedGB: Double { Double(usedBytes) / 1_000_000_000.0 }
    public var totalGB: Double { Double(totalBytes) / 1_000_000_000.0 }

    public var freeGB: Double {
        guard totalBytes >= usedBytes else { return 0 }
        return Double(totalBytes - usedBytes) / 1_000_000_000.0
    }

    public var totalThroughputBytesPerSec: Double {
        readBytesPerSec + writeBytesPerSec
    }

    public var totalIOPS: Double {
        readIOPS + writeIOPS
    }

    public init(
        usedBytes: UInt64,
        totalBytes: UInt64,
        readBytesPerSec: Double = 0,
        writeBytesPerSec: Double = 0,
        readIOPS: Double = 0,
        writeIOPS: Double = 0,
        totalReadBytes: UInt64 = 0,
        totalWriteBytes: UInt64 = 0
    ) {
        self.usedBytes = usedBytes
        self.totalBytes = totalBytes
        self.readBytesPerSec = readBytesPerSec
        self.writeBytesPerSec = writeBytesPerSec
        self.readIOPS = readIOPS
        self.writeIOPS = writeIOPS
        self.totalReadBytes = totalReadBytes
        self.totalWriteBytes = totalWriteBytes
    }

    public static let zero = DiskMetrics(usedBytes: 0, totalBytes: 0)

    public static func formatRate(_ bytesPerSec: Double) -> String {
        if bytesPerSec >= 1_073_741_824 {
            return String(format: "%.2f GB/s", bytesPerSec / 1_073_741_824)
        } else if bytesPerSec >= 1_048_576 {
            return String(format: "%.1f MB/s", bytesPerSec / 1_048_576)
        } else if bytesPerSec >= 1_024 {
            return String(format: "%.0f KB/s", bytesPerSec / 1_024)
        } else {
            return String(format: "%.0f B/s", max(0, bytesPerSec))
        }
    }
}

public struct BatteryMetrics: Sendable, Equatable {
    public let levelPercent: Double
    public let isCharging: Bool
    public let isPresent: Bool
    public let powerSource: String
    public let timeRemainingMinutes: Int?
    public let voltageVolts: Double?
    public let powerWatts: Double?
    public let cycleCount: Int?
    public let healthPercent: Double?
    public let temperatureCelsius: Double?

    public init(
        levelPercent: Double,
        isCharging: Bool,
        isPresent: Bool,
        powerSource: String = "AC",
        timeRemainingMinutes: Int? = nil,
        voltageVolts: Double? = nil,
        powerWatts: Double? = nil,
        cycleCount: Int? = nil,
        healthPercent: Double? = nil,
        temperatureCelsius: Double? = nil
    ) {
        self.levelPercent = levelPercent
        self.isCharging = isCharging
        self.isPresent = isPresent
        self.powerSource = powerSource
        self.timeRemainingMinutes = timeRemainingMinutes
        self.voltageVolts = voltageVolts
        self.powerWatts = powerWatts
        self.cycleCount = cycleCount
        self.healthPercent = healthPercent
        self.temperatureCelsius = temperatureCelsius
    }

    public static let absent = BatteryMetrics(levelPercent: 100, isCharging: false, isPresent: false, powerSource: "AC")

    public var formattedTimeRemaining: String {
        guard let mins = timeRemainingMinutes, mins > 0 else { return isCharging ? "Charging" : "AC" }
        let h = mins / 60
        let m = mins % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    public var formattedPowerWatts: String {
        guard let w = powerWatts else { return "--W" }
        let sign = w > 0.05 ? "+" : (w < -0.05 ? "-" : "")
        return String(format: "%@%.1fW", sign, abs(w))
    }
}

public struct SystemStatusMetrics: Sendable, Equatable {
    public let hostName: String
    public let osVersion: String
    public let uptimeSeconds: TimeInterval
    public let loadAvg1m: Double
    public let loadAvg5m: Double
    public let loadAvg15m: Double
    public let thermalState: String
    public let isThermalElevated: Bool
    public let chipName: String
    public let architecture: String
    public let totalProcessCount: Int
    public let totalThreadCount: Int

    public init(
        hostName: String = "Mac",
        osVersion: String = "macOS",
        uptimeSeconds: TimeInterval = 0,
        loadAvg1m: Double = 0,
        loadAvg5m: Double = 0,
        loadAvg15m: Double = 0,
        thermalState: String = "NOMINAL",
        isThermalElevated: Bool = false,
        chipName: String = "Apple Silicon",
        architecture: String = "arm64",
        totalProcessCount: Int = 0,
        totalThreadCount: Int = 0
    ) {
        self.hostName = hostName
        self.osVersion = osVersion
        self.uptimeSeconds = uptimeSeconds
        self.loadAvg1m = loadAvg1m
        self.loadAvg5m = loadAvg5m
        self.loadAvg15m = loadAvg15m
        self.thermalState = thermalState
        self.isThermalElevated = isThermalElevated
        self.chipName = chipName
        self.architecture = architecture
        self.totalProcessCount = totalProcessCount
        self.totalThreadCount = totalThreadCount
    }

    public static let zero = SystemStatusMetrics()

    public var formattedUptime: String {
        let total = Int(max(0, uptimeSeconds))
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let mins = (total % 3600) / 60
        if days > 0 {
            return "\(days)d \(hours)h \(mins)m"
        } else {
            return "\(hours)h \(mins)m"
        }
    }
}

public struct ProcessMetric: Sendable, Equatable, Identifiable {
    public let id: String
    public let pid: Int32
    public let name: String
    public let cpuPercent: Double
    public let memoryMB: Double

    public init(id: String? = nil, pid: Int32 = 0, name: String, cpuPercent: Double, memoryMB: Double = 0) {
        self.id = id ?? "\(pid)-\(name)"
        self.pid = pid
        self.name = name
        self.cpuPercent = cpuPercent
        self.memoryMB = memoryMB
    }
}

public struct ProcessSampleResult: Sendable, Equatable {
    public let topProcesses: [ProcessMetric]
    public let totalProcessCount: Int
    public let totalThreadCount: Int

    public init(topProcesses: [ProcessMetric], totalProcessCount: Int, totalThreadCount: Int) {
        self.topProcesses = topProcesses
        self.totalProcessCount = totalProcessCount
        self.totalThreadCount = totalThreadCount
    }

    public static let empty = ProcessSampleResult(topProcesses: [], totalProcessCount: 0, totalThreadCount: 0)
}

/// 将来の任意コマンド・API連携プラグイン用の汎用メトリクスモデル
public struct CustomMetric: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let value: String
    public let subtitle: String?

    public init(id: String, title: String, value: String, subtitle: String? = nil) {
        self.id = id
        self.title = title
        self.value = value
        self.subtitle = subtitle
    }
}

public enum TelemetryAlertLevel: String, Sendable, Equatable {
    case nominal = "NOMINAL"
    case elevated = "ELEVATED"
    case critical = "CRITICAL"
}

public enum TelemetryLogSeverity: String, Sendable, Equatable {
    case info = "INFO"
    case event = "EVT"
    case warning = "WARN"
}

public struct TelemetryLogEntry: Sendable, Equatable, Identifiable {
    public let id: UInt64
    public let timestamp: Date
    public let severity: TelemetryLogSeverity
    public let message: String

    public init(id: UInt64, timestamp: Date, severity: TelemetryLogSeverity, message: String) {
        self.id = id
        self.timestamp = timestamp
        self.severity = severity
        self.message = message
    }
}

public enum SubsystemLEDState: Sendable, Equatable {
    case nominal
    case active
    case elevated
    case critical
    case standby
}

public struct SubsystemIndicator: Sendable, Equatable, Identifiable {
    public let id: String
    public let code: String
    public let state: SubsystemLEDState

    public init(code: String, state: SubsystemLEDState) {
        self.id = code
        self.code = code
        self.state = state
    }
}

/// 2層レンダリング分離の「高速補間レイヤー」用軽量モデル（連続値・波形のみ保持しテキスト/ログ差分を遮断）
public struct SmoothTelemetryState: Sendable, Equatable {
    public let timestamp: Date
    public let cpuTotal: Double
    public let cpuUser: Double
    public let cpuSystem: Double
    public let cpuIdle: Double
    public let coreUsages: [Double]

    public let memoryUsedBytes: UInt64
    public let memoryTotalBytes: UInt64
    public let memoryActiveBytes: UInt64
    public let memoryWiredBytes: UInt64
    public let memoryCompressedBytes: UInt64
    public let memorySwapUsedBytes: UInt64
    public let memorySwapTotalBytes: UInt64

    public let gpuAvailable: Bool
    public let gpuUsagePercent: Double
    public let gpuRendererPercent: Double?
    public let gpuTilerPercent: Double?
    public let gpuInUseMemoryBytes: UInt64
    public let gpuAllocatedMemoryBytes: UInt64

    public let netDownBytesPerSec: Double
    public let netUpBytesPerSec: Double

    public let diskUsagePercent: Double
    public let diskReadBytesPerSec: Double
    public let diskWriteBytesPerSec: Double
    public let diskReadIOPS: Double
    public let diskWriteIOPS: Double

    public let batteryPresent: Bool
    public let batteryLevelPercent: Double
    public let batteryPowerWatts: Double?

    public let loadAvg1m: Double
    public let loadAvg5m: Double
    public let loadAvg15m: Double
    public let thermalNormalizedPercent: Double

    public let cpuHistory: [Double]
    public let gpuHistory: [Double]
    public let memoryHistory: [Double]
    public let memoryActivityHistory: [Double]
    public let netDownHistory: [Double]
    public let netUpHistory: [Double]
    public let diskIOHistory: [Double]
    /// 0.0...1.0 の水平スクロール進行度（波形が N+1 点スライドウィンドウのときのみ非ゼロ）
    public let waveScrollProgress: Double
    /// 現在の履歴配列が N+1 点スライドウィンドウになっているか
    public let isWaveSlidingWindow: Bool

    public var memoryUsagePercent: Double {
        guard memoryTotalBytes > 0 else { return 0 }
        return min(100, max(0, (Double(memoryUsedBytes) / Double(memoryTotalBytes)) * 100.0))
    }

    public var memoryUsedGB: Double { Double(memoryUsedBytes) / 1_073_741_824.0 }
    public var memoryTotalGB: Double { Double(memoryTotalBytes) / 1_073_741_824.0 }
    public var memoryActiveGB: Double { Double(memoryActiveBytes) / 1_073_741_824.0 }
    public var memoryWiredGB: Double { Double(memoryWiredBytes) / 1_073_741_824.0 }
    public var memoryCompressedGB: Double { Double(memoryCompressedBytes) / 1_073_741_824.0 }
    public var memoryFreeGB: Double { max(0, memoryTotalGB - memoryUsedGB) }
    public var memorySwapUsedGB: Double { Double(memorySwapUsedBytes) / 1_073_741_824.0 }
    public var gpuVRAMUsagePercent: Double {
        guard gpuAllocatedMemoryBytes > 0 else { return 0 }
        return min(100, max(0, (Double(gpuInUseMemoryBytes) / Double(gpuAllocatedMemoryBytes)) * 100.0))
    }

    public init(snapshot: TelemetrySnapshot) {
        self.timestamp = snapshot.timestamp
        self.cpuTotal = snapshot.cpu.totalUsage
        self.cpuUser = snapshot.cpu.userUsage
        self.cpuSystem = snapshot.cpu.systemUsage
        self.cpuIdle = snapshot.cpu.idleUsage
        self.coreUsages = snapshot.cpu.coreUsages

        self.memoryUsedBytes = snapshot.memory.usedBytes
        self.memoryTotalBytes = snapshot.memory.totalBytes
        self.memoryActiveBytes = snapshot.memory.activeBytes
        self.memoryWiredBytes = snapshot.memory.wiredBytes
        self.memoryCompressedBytes = snapshot.memory.compressedBytes
        self.memorySwapUsedBytes = snapshot.memory.swapUsedBytes
        self.memorySwapTotalBytes = snapshot.memory.swapTotalBytes

        self.gpuAvailable = snapshot.gpu.available
        self.gpuUsagePercent = snapshot.gpu.usagePercent
        self.gpuRendererPercent = snapshot.gpu.rendererPercent
        self.gpuTilerPercent = snapshot.gpu.tilerPercent
        self.gpuInUseMemoryBytes = snapshot.gpu.inUseMemoryBytes
        self.gpuAllocatedMemoryBytes = snapshot.gpu.allocatedMemoryBytes

        self.netDownBytesPerSec = snapshot.network.downloadBytesPerSec
        self.netUpBytesPerSec = snapshot.network.uploadBytesPerSec

        self.diskUsagePercent = snapshot.disk.usagePercent
        self.diskReadBytesPerSec = snapshot.disk.readBytesPerSec
        self.diskWriteBytesPerSec = snapshot.disk.writeBytesPerSec
        self.diskReadIOPS = snapshot.disk.readIOPS
        self.diskWriteIOPS = snapshot.disk.writeIOPS

        self.batteryPresent = snapshot.battery.isPresent
        self.batteryLevelPercent = snapshot.battery.levelPercent
        self.batteryPowerWatts = snapshot.battery.powerWatts

        self.loadAvg1m = snapshot.system.loadAvg1m
        self.loadAvg5m = snapshot.system.loadAvg5m
        self.loadAvg15m = snapshot.system.loadAvg15m
        self.thermalNormalizedPercent = snapshot.thermalNormalizedPercent

        self.cpuHistory = snapshot.cpuHistory
        self.gpuHistory = snapshot.gpuHistory
        self.memoryHistory = snapshot.memoryHistory
        self.memoryActivityHistory = snapshot.memoryActivityHistory
        self.netDownHistory = snapshot.netDownHistory
        self.netUpHistory = snapshot.netUpHistory
        self.diskIOHistory = snapshot.diskIOHistory
        self.waveScrollProgress = 0.0
        self.isWaveSlidingWindow = false
    }

    private init(
        timestamp: Date,
        cpuTotal: Double,
        cpuUser: Double,
        cpuSystem: Double,
        cpuIdle: Double,
        coreUsages: [Double],
        memoryUsedBytes: UInt64,
        memoryTotalBytes: UInt64,
        memoryActiveBytes: UInt64,
        memoryWiredBytes: UInt64,
        memoryCompressedBytes: UInt64,
        memorySwapUsedBytes: UInt64,
        memorySwapTotalBytes: UInt64,
        gpuAvailable: Bool,
        gpuUsagePercent: Double,
        gpuRendererPercent: Double?,
        gpuTilerPercent: Double?,
        gpuInUseMemoryBytes: UInt64,
        gpuAllocatedMemoryBytes: UInt64,
        netDownBytesPerSec: Double,
        netUpBytesPerSec: Double,
        diskUsagePercent: Double,
        diskReadBytesPerSec: Double,
        diskWriteBytesPerSec: Double,
        diskReadIOPS: Double,
        diskWriteIOPS: Double,
        batteryPresent: Bool,
        batteryLevelPercent: Double,
        batteryPowerWatts: Double?,
        loadAvg1m: Double,
        loadAvg5m: Double,
        loadAvg15m: Double,
        thermalNormalizedPercent: Double,
        cpuHistory: [Double],
        gpuHistory: [Double],
        memoryHistory: [Double],
        memoryActivityHistory: [Double],
        netDownHistory: [Double],
        netUpHistory: [Double],
        diskIOHistory: [Double],
        waveScrollProgress: Double = 0.0,
        isWaveSlidingWindow: Bool = false
    ) {
        self.timestamp = timestamp
        self.cpuTotal = cpuTotal
        self.cpuUser = cpuUser
        self.cpuSystem = cpuSystem
        self.cpuIdle = cpuIdle
        self.coreUsages = coreUsages
        self.memoryUsedBytes = memoryUsedBytes
        self.memoryTotalBytes = memoryTotalBytes
        self.memoryActiveBytes = memoryActiveBytes
        self.memoryWiredBytes = memoryWiredBytes
        self.memoryCompressedBytes = memoryCompressedBytes
        self.memorySwapUsedBytes = memorySwapUsedBytes
        self.memorySwapTotalBytes = memorySwapTotalBytes
        self.gpuAvailable = gpuAvailable
        self.gpuUsagePercent = gpuUsagePercent
        self.gpuRendererPercent = gpuRendererPercent
        self.gpuTilerPercent = gpuTilerPercent
        self.gpuInUseMemoryBytes = gpuInUseMemoryBytes
        self.gpuAllocatedMemoryBytes = gpuAllocatedMemoryBytes
        self.netDownBytesPerSec = netDownBytesPerSec
        self.netUpBytesPerSec = netUpBytesPerSec
        self.diskUsagePercent = diskUsagePercent
        self.diskReadBytesPerSec = diskReadBytesPerSec
        self.diskWriteBytesPerSec = diskWriteBytesPerSec
        self.diskReadIOPS = diskReadIOPS
        self.diskWriteIOPS = diskWriteIOPS
        self.batteryPresent = batteryPresent
        self.batteryLevelPercent = batteryLevelPercent
        self.batteryPowerWatts = batteryPowerWatts
        self.loadAvg1m = loadAvg1m
        self.loadAvg5m = loadAvg5m
        self.loadAvg15m = loadAvg15m
        self.thermalNormalizedPercent = thermalNormalizedPercent
        self.cpuHistory = cpuHistory
        self.gpuHistory = gpuHistory
        self.memoryHistory = memoryHistory
        self.memoryActivityHistory = memoryActivityHistory
        self.netDownHistory = netDownHistory
        self.netUpHistory = netUpHistory
        self.diskIOHistory = diskIOHistory
        self.waveScrollProgress = waveScrollProgress
        self.isWaveSlidingWindow = isWaveSlidingWindow
    }

    public static let empty = SmoothTelemetryState(snapshot: .empty)

    /// 視覚的な変化量の最大値（%相当）を算出し、変化が微小なサンプルの無駄な補間を省略する
    public func maxVisualDelta(to target: SmoothTelemetryState) -> Double {
        var m = max(
            abs(cpuTotal - target.cpuTotal),
            max(
                abs(memoryUsagePercent - target.memoryUsagePercent),
                max(
                    abs(gpuUsagePercent - target.gpuUsagePercent),
                    max(
                        abs((netDownHistory.last ?? 0) - (target.netDownHistory.last ?? 0)),
                        max(
                            abs((netUpHistory.last ?? 0) - (target.netUpHistory.last ?? 0)),
                            max(
                                abs((diskIOHistory.last ?? 0) - (target.diskIOHistory.last ?? 0)),
                                abs((memoryActivityHistory.last ?? 0) - (target.memoryActivityHistory.last ?? 0))
                            )
                        )
                    )
                )
            )
        )
        if coreUsages.count == target.coreUsages.count {
            for (a, b) in zip(coreUsages, target.coreUsages) {
                let d = abs(a - b)
                if d > m { m = d }
            }
        } else {
            m = max(m, 100)
        }
        return m
    }

    public func interpolated(
        to target: SmoothTelemetryState,
        progress rawT: Double,
        scrollProgress rawScroll: Double? = nil
    ) -> SmoothTelemetryState {
        let t = min(1.0, max(0.0, rawT))
        let scrollT = min(1.0, max(0.0, rawScroll ?? t))
        if t <= 0.001 && scrollT <= 0.001 { return self }
        if t >= 0.999 && scrollT >= 0.999 { return target }

        func lerp(_ a: Double, _ b: Double) -> Double {
            a + (b - a) * t
        }
        func lerpOpt(_ a: Double?, _ b: Double?) -> Double? {
            guard let b else { return nil }
            guard let a else { return b }
            return lerp(a, b)
        }
        func lerpU64(_ a: UInt64, _ b: UInt64) -> UInt64 {
            let v = Double(a) + (Double(b) - Double(a)) * t
            return UInt64(max(0, v.rounded()))
        }
        func lerpArray(_ a: [Double], _ b: [Double]) -> [Double] {
            guard a.count == b.count else { return b }
            return zip(a, b).map { lerp($0, $1) }
        }
        /// 履歴バッファが定常長に達している場合は「前回配列 + 新値1点」の N+1 点スライドウィンドウを返し、
        /// 描画側で X 座標を -step * waveScrollProgress だけ平行移動させることで段差ゼロの水平スクロールを実現する
        func slidingHistory(_ a: [Double], _ b: [Double]) -> [Double] {
            guard !b.isEmpty else { return b }
            if a.count == b.count, a.count >= 4, let nextLast = b.last {
                var window = a
                window.append(nextLast)
                return window
            }
            var out = b
            if let prevLast = a.last, let nextLast = b.last {
                out[out.count - 1] = lerp(prevLast, nextLast)
            }
            return out
        }

        let canSlide = cpuHistory.count == target.cpuHistory.count && cpuHistory.count >= 4

        return SmoothTelemetryState(
            timestamp: Date(
                timeIntervalSinceReferenceDate: timestamp.timeIntervalSinceReferenceDate
                    + (target.timestamp.timeIntervalSinceReferenceDate - timestamp.timeIntervalSinceReferenceDate) * scrollT
            ),
            cpuTotal: lerp(cpuTotal, target.cpuTotal),
            cpuUser: lerp(cpuUser, target.cpuUser),
            cpuSystem: lerp(cpuSystem, target.cpuSystem),
            cpuIdle: lerp(cpuIdle, target.cpuIdle),
            coreUsages: lerpArray(coreUsages, target.coreUsages),
            memoryUsedBytes: lerpU64(memoryUsedBytes, target.memoryUsedBytes),
            memoryTotalBytes: target.memoryTotalBytes,
            memoryActiveBytes: lerpU64(memoryActiveBytes, target.memoryActiveBytes),
            memoryWiredBytes: lerpU64(memoryWiredBytes, target.memoryWiredBytes),
            memoryCompressedBytes: lerpU64(memoryCompressedBytes, target.memoryCompressedBytes),
            memorySwapUsedBytes: lerpU64(memorySwapUsedBytes, target.memorySwapUsedBytes),
            memorySwapTotalBytes: target.memorySwapTotalBytes,
            gpuAvailable: target.gpuAvailable,
            gpuUsagePercent: lerp(gpuUsagePercent, target.gpuUsagePercent),
            gpuRendererPercent: lerpOpt(gpuRendererPercent, target.gpuRendererPercent),
            gpuTilerPercent: lerpOpt(gpuTilerPercent, target.gpuTilerPercent),
            gpuInUseMemoryBytes: lerpU64(gpuInUseMemoryBytes, target.gpuInUseMemoryBytes),
            gpuAllocatedMemoryBytes: lerpU64(gpuAllocatedMemoryBytes, target.gpuAllocatedMemoryBytes),
            netDownBytesPerSec: lerp(netDownBytesPerSec, target.netDownBytesPerSec),
            netUpBytesPerSec: lerp(netUpBytesPerSec, target.netUpBytesPerSec),
            diskUsagePercent: lerp(diskUsagePercent, target.diskUsagePercent),
            diskReadBytesPerSec: lerp(diskReadBytesPerSec, target.diskReadBytesPerSec),
            diskWriteBytesPerSec: lerp(diskWriteBytesPerSec, target.diskWriteBytesPerSec),
            diskReadIOPS: lerp(diskReadIOPS, target.diskReadIOPS),
            diskWriteIOPS: lerp(diskWriteIOPS, target.diskWriteIOPS),
            batteryPresent: target.batteryPresent,
            batteryLevelPercent: lerp(batteryLevelPercent, target.batteryLevelPercent),
            batteryPowerWatts: lerpOpt(batteryPowerWatts, target.batteryPowerWatts),
            loadAvg1m: lerp(loadAvg1m, target.loadAvg1m),
            loadAvg5m: lerp(loadAvg5m, target.loadAvg5m),
            loadAvg15m: lerp(loadAvg15m, target.loadAvg15m),
            thermalNormalizedPercent: lerp(thermalNormalizedPercent, target.thermalNormalizedPercent),
            cpuHistory: slidingHistory(cpuHistory, target.cpuHistory),
            gpuHistory: slidingHistory(gpuHistory, target.gpuHistory),
            memoryHistory: slidingHistory(memoryHistory, target.memoryHistory),
            memoryActivityHistory: slidingHistory(memoryActivityHistory, target.memoryActivityHistory),
            netDownHistory: slidingHistory(netDownHistory, target.netDownHistory),
            netUpHistory: slidingHistory(netUpHistory, target.netUpHistory),
            diskIOHistory: slidingHistory(diskIOHistory, target.diskIOHistory),
            waveScrollProgress: canSlide ? scrollT : 0.0,
            isWaveSlidingWindow: canSlide
        )
    }
}

public struct TelemetrySnapshot: Sendable, Equatable {
    public let timestamp: Date
    public let frameSequence: UInt64
    public let cpu: CPUMetrics
    public let memory: MemoryMetrics
    public let gpu: GPUMetrics
    public let network: NetworkMetrics
    public let disk: DiskMetrics
    public let battery: BatteryMetrics
    public let system: SystemStatusMetrics
    public let topProcesses: [ProcessMetric]
    public let cpuHistory: [Double]
    public let gpuHistory: [Double]
    public let memoryHistory: [Double]
    public let memoryActivityHistory: [Double]
    public let netDownHistory: [Double]
    public let netUpHistory: [Double]
    public let diskIOHistory: [Double]
    public let telemetryLog: [String]
    public let logEntries: [TelemetryLogEntry]
    public let customMetrics: [CustomMetric]
    public let hexTelemetryLine: String
    public let crc16Hex: String

    public var alertLevel: TelemetryAlertLevel {
        if system.thermalState == "CRITICAL" || cpu.totalUsage >= 92 || memory.usagePercent >= 93 {
            return .critical
        }
        if system.isThermalElevated || cpu.totalUsage >= 78 || memory.usagePercent >= 85 || memory.swapUsedGB >= 4.0 {
            return .elevated
        }
        return .nominal
    }

    public var thermalNormalizedPercent: Double {
        switch system.thermalState.uppercased() {
        case "CRITICAL": return 100
        case "SERIOUS": return 76
        case "FAIR": return 46
        default: return 18
        }
    }

    /// 12系統のサブシステム状態を実測値から算出（SFタクティカルLEDバンク用）
    public var subsystemIndicators: [SubsystemIndicator] {
        let cpuState: SubsystemLEDState = cpu.totalUsage >= 90 ? .critical : (cpu.totalUsage >= 72 ? .elevated : (cpu.totalUsage >= 18 ? .active : .nominal))
        let memState: SubsystemLEDState = memory.usagePercent >= 92 ? .critical : (memory.usagePercent >= 82 ? .elevated : .nominal)
        let gpuState: SubsystemLEDState = !gpu.available ? .standby : (gpu.usagePercent >= 85 ? .elevated : (gpu.usagePercent >= 12 ? .active : .nominal))
        let netRate = network.downloadBytesPerSec + network.uploadBytesPerSec
        let netState: SubsystemLEDState = netRate >= 10_485_760 ? .elevated : (netRate >= 10_240 ? .active : .nominal)
        let ioState: SubsystemLEDState = disk.totalThroughputBytesPerSec >= 104_857_600 ? .elevated : (disk.totalThroughputBytesPerSec >= 131_072 ? .active : .nominal)
        let thmState: SubsystemLEDState = system.thermalState == "CRITICAL" ? .critical : (system.isThermalElevated ? .elevated : .nominal)
        let pwrState: SubsystemLEDState = !battery.isPresent ? .nominal : (battery.levelPercent < 15 ? .critical : (battery.levelPercent < 25 ? .elevated : (battery.isCharging ? .active : .nominal)))
        let swpState: SubsystemLEDState = memory.swapUsedGB >= 6.0 ? .critical : (memory.swapUsedGB >= 2.0 ? .elevated : (memory.swapUsedGB > 0.1 ? .active : .nominal))
        let prcState: SubsystemLEDState = (topProcesses.first?.cpuPercent ?? 0) >= 120 ? .elevated : (system.totalProcessCount > 0 ? .active : .standby)
        let busState: SubsystemLEDState = disk.totalIOPS >= 500 || netRate >= 5_242_880 ? .active : .nominal
        let synState: SubsystemLEDState = frameSequence > 0 ? .active : .standby
        let secState: SubsystemLEDState = alertLevel == .critical ? .critical : (alertLevel == .elevated ? .elevated : .nominal)

        return [
            SubsystemIndicator(code: "CPU", state: cpuState),
            SubsystemIndicator(code: "MEM", state: memState),
            SubsystemIndicator(code: "GPU", state: gpuState),
            SubsystemIndicator(code: "NET", state: netState),
            SubsystemIndicator(code: "I/O", state: ioState),
            SubsystemIndicator(code: "THM", state: thmState),
            SubsystemIndicator(code: "PWR", state: pwrState),
            SubsystemIndicator(code: "SWP", state: swpState),
            SubsystemIndicator(code: "PRC", state: prcState),
            SubsystemIndicator(code: "BUS", state: busState),
            SubsystemIndicator(code: "SYN", state: synState),
            SubsystemIndicator(code: "SEC", state: secState)
        ]
    }

    public init(
        timestamp: Date = Date(),
        frameSequence: UInt64 = 0,
        cpu: CPUMetrics = .zero,
        memory: MemoryMetrics = .zero,
        gpu: GPUMetrics = .unavailable,
        network: NetworkMetrics = .zero,
        disk: DiskMetrics = .zero,
        battery: BatteryMetrics = .absent,
        system: SystemStatusMetrics = .zero,
        topProcesses: [ProcessMetric] = [],
        cpuHistory: [Double] = [],
        gpuHistory: [Double] = [],
        memoryHistory: [Double] = [],
        memoryActivityHistory: [Double] = [],
        netDownHistory: [Double] = [],
        netUpHistory: [Double] = [],
        diskIOHistory: [Double] = [],
        telemetryLog: [String] = [],
        logEntries: [TelemetryLogEntry] = [],
        customMetrics: [CustomMetric] = [],
        hexTelemetryLine: String = "",
        crc16Hex: String = "0000"
    ) {
        self.timestamp = timestamp
        self.frameSequence = frameSequence
        self.cpu = cpu
        self.memory = memory
        self.gpu = gpu
        self.network = network
        self.disk = disk
        self.battery = battery
        self.system = system
        self.topProcesses = topProcesses
        self.cpuHistory = cpuHistory
        self.gpuHistory = gpuHistory
        self.memoryHistory = memoryHistory
        self.memoryActivityHistory = memoryActivityHistory
        self.netDownHistory = netDownHistory
        self.netUpHistory = netUpHistory
        self.diskIOHistory = diskIOHistory
        self.telemetryLog = telemetryLog
        self.logEntries = logEntries
        self.customMetrics = customMetrics
        self.hexTelemetryLine = hexTelemetryLine
        self.crc16Hex = crc16Hex
    }

    public static let empty = TelemetrySnapshot()

    /// 16バイト実測テレメトリHEXパケットとCRC-16/CCITTチェックサムを生成
    public static func encodeTelemetryPacket(
        frameSequence: UInt64,
        cpu: CPUMetrics,
        memory: MemoryMetrics,
        gpu: GPUMetrics,
        network: NetworkMetrics,
        disk: DiskMetrics,
        battery: BatteryMetrics,
        system: SystemStatusMetrics
    ) -> (hexLine: String, crc16Hex: String) {
        func clampByte(_ v: Double) -> UInt8 {
            UInt8(min(255, max(0, Int(v.rounded()))))
        }

        let seqHi = UInt8((frameSequence >> 8) & 0xFF)
        let seqLo = UInt8(frameSequence & 0xFF)
        let cpuByte = clampByte(cpu.totalUsage * 2.55)
        let usrByte = clampByte(cpu.userUsage * 2.55)
        let sysByte = clampByte(cpu.systemUsage * 2.55)
        let memByte = clampByte(memory.usagePercent * 2.55)
        let gpuByte = clampByte((gpu.available ? gpu.usagePercent : 0) * 2.55)
        let rxLog = network.downloadBytesPerSec > 1 ? log10(network.downloadBytesPerSec) * 32.0 : 0
        let txLog = network.uploadBytesPerSec > 1 ? log10(network.uploadBytesPerSec) * 32.0 : 0
        let ioLog = disk.totalThroughputBytesPerSec > 1 ? log10(disk.totalThroughputBytesPerSec) * 28.0 : 0
        let batByte = battery.isPresent ? clampByte(battery.levelPercent * 2.55) : 0xFF
        let loadByte = clampByte(system.loadAvg1m * 16.0)
        let procHi = UInt8((min(65535, system.totalProcessCount) >> 8) & 0xFF)
        let procLo = UInt8(min(65535, system.totalProcessCount) & 0xFF)
        let swpByte = clampByte(memory.swapUsedGB * 24.0)
        let thmByte: UInt8 = {
            switch system.thermalState.uppercased() {
            case "CRITICAL": return 0xF0
            case "SERIOUS": return 0xB0
            case "FAIR": return 0x60
            default: return 0x10
            }
        }()

        let bytes: [UInt8] = [
            seqHi, seqLo, cpuByte, usrByte,
            sysByte, memByte, gpuByte, clampByte(rxLog),
            clampByte(txLog), clampByte(ioLog), batByte, loadByte,
            procHi, procLo, swpByte, thmByte
        ]

        // CRC-16/CCITT-FALSE
        var crc: UInt16 = 0xFFFF
        for b in bytes {
            crc ^= UInt16(b) << 8
            for _ in 0..<8 {
                if (crc & 0x8000) != 0 {
                    crc = (crc << 1) ^ 0x1021
                } else {
                    crc <<= 1
                }
            }
        }

        let hexLine = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        let crcHex = String(format: "%04X", crc)
        return (hexLine, crcHex)
    }

    /// 2つのスナップショット間の連続値を滑らかに補間する
    public func interpolated(to target: TelemetrySnapshot, progress rawT: Double) -> TelemetrySnapshot {
        let t = min(1.0, max(0.0, rawT))
        if t <= 0.001 { return self }
        if t >= 0.999 { return target }

        let smooth = SmoothTelemetryState(snapshot: self)
            .interpolated(to: SmoothTelemetryState(snapshot: target), progress: t)

        let blendedCPU = CPUMetrics(
            totalUsage: smooth.cpuTotal,
            userUsage: smooth.cpuUser,
            systemUsage: smooth.cpuSystem,
            idleUsage: smooth.cpuIdle,
            coreUsages: smooth.coreUsages,
            performanceCoreCount: target.cpu.performanceCoreCount,
            efficiencyCoreCount: target.cpu.efficiencyCoreCount
        )

        let blendedMemory = MemoryMetrics(
            usedBytes: smooth.memoryUsedBytes,
            totalBytes: smooth.memoryTotalBytes,
            activeBytes: smooth.memoryActiveBytes,
            wiredBytes: smooth.memoryWiredBytes,
            compressedBytes: smooth.memoryCompressedBytes,
            swapUsedBytes: smooth.memorySwapUsedBytes,
            swapTotalBytes: smooth.memorySwapTotalBytes,
            faultsPerSec: target.memory.faultsPerSec,
            pageInsPerSec: target.memory.pageInsPerSec,
            pageOutsPerSec: target.memory.pageOutsPerSec
        )

        let blendedGPU = GPUMetrics(
            usagePercent: smooth.gpuUsagePercent,
            available: smooth.gpuAvailable,
            rendererPercent: smooth.gpuRendererPercent,
            tilerPercent: smooth.gpuTilerPercent,
            inUseMemoryBytes: smooth.gpuInUseMemoryBytes,
            allocatedMemoryBytes: smooth.gpuAllocatedMemoryBytes
        )

        let blendedNetwork = NetworkMetrics(
            downloadBytesPerSec: smooth.netDownBytesPerSec,
            uploadBytesPerSec: smooth.netUpBytesPerSec,
            totalReceivedBytes: target.network.totalReceivedBytes,
            totalSentBytes: target.network.totalSentBytes,
            activeInterface: target.network.activeInterface,
            localIPAddress: target.network.localIPAddress
        )

        let blendedDisk = DiskMetrics(
            usedBytes: target.disk.usedBytes,
            totalBytes: target.disk.totalBytes,
            readBytesPerSec: smooth.diskReadBytesPerSec,
            writeBytesPerSec: smooth.diskWriteBytesPerSec,
            readIOPS: smooth.diskReadIOPS,
            writeIOPS: smooth.diskWriteIOPS,
            totalReadBytes: target.disk.totalReadBytes,
            totalWriteBytes: target.disk.totalWriteBytes
        )

        let blendedBattery = BatteryMetrics(
            levelPercent: smooth.batteryLevelPercent,
            isCharging: target.battery.isCharging,
            isPresent: target.battery.isPresent,
            powerSource: target.battery.powerSource,
            timeRemainingMinutes: target.battery.timeRemainingMinutes,
            voltageVolts: target.battery.voltageVolts,
            powerWatts: smooth.batteryPowerWatts,
            cycleCount: target.battery.cycleCount,
            healthPercent: target.battery.healthPercent,
            temperatureCelsius: target.battery.temperatureCelsius
        )

        let blendedSystem = SystemStatusMetrics(
            hostName: target.system.hostName,
            osVersion: target.system.osVersion,
            uptimeSeconds: target.system.uptimeSeconds,
            loadAvg1m: smooth.loadAvg1m,
            loadAvg5m: smooth.loadAvg5m,
            loadAvg15m: smooth.loadAvg15m,
            thermalState: target.system.thermalState,
            isThermalElevated: target.system.isThermalElevated,
            chipName: target.system.chipName,
            architecture: target.system.architecture,
            totalProcessCount: target.system.totalProcessCount,
            totalThreadCount: target.system.totalThreadCount
        )

        return TelemetrySnapshot(
            timestamp: smooth.timestamp,
            frameSequence: target.frameSequence,
            cpu: blendedCPU,
            memory: blendedMemory,
            gpu: blendedGPU,
            network: blendedNetwork,
            disk: blendedDisk,
            battery: blendedBattery,
            system: blendedSystem,
            topProcesses: target.topProcesses,
            cpuHistory: smooth.cpuHistory,
            gpuHistory: smooth.gpuHistory,
            memoryHistory: smooth.memoryHistory,
            memoryActivityHistory: smooth.memoryActivityHistory,
            netDownHistory: smooth.netDownHistory,
            netUpHistory: smooth.netUpHistory,
            diskIOHistory: smooth.diskIOHistory,
            telemetryLog: target.telemetryLog,
            logEntries: target.logEntries,
            customMetrics: target.customMetrics,
            hexTelemetryLine: target.hexTelemetryLine,
            crc16Hex: target.crc16Hex
        )
    }
}
