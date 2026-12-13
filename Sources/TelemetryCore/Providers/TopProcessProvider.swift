import Darwin
import Foundation

public actor TopProcessProvider: MetricProvider {
    public nonisolated let identifier = "system.topProcesses"

    private let limit: Int
    private let minInterval: TimeInterval
    private var lastFetch: Date = .distantPast
    private var cached: ProcessSampleResult = .empty
    private var previousCPUTimesNs: [pid_t: UInt64] = [:]
    private var previousSampleUptime: TimeInterval?
    private let timebaseNumer: UInt64
    private let timebaseDenom: UInt64
    private let selfPID: pid_t

    public init(limit: Int = 14, minInterval: TimeInterval = 1.5) {
        self.limit = limit
        self.minInterval = minInterval
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        self.timebaseNumer = info.numer > 0 ? UInt64(info.numer) : 1
        self.timebaseDenom = info.denom > 0 ? UInt64(info.denom) : 1
        self.selfPID = getpid()
    }

    public func sample() async -> ProcessSampleResult {
        let now = Date()
        if now.timeIntervalSince(lastFetch) < minInterval, !cached.topProcesses.isEmpty {
            return cached
        }

        let fetched = collectViaLibproc(limit: limit)
        lastFetch = now
        if fetched.totalProcessCount > 0 || !fetched.topProcesses.isEmpty {
            cached = fetched
        }
        return cached
    }

    private func collectViaLibproc(limit: Int) -> ProcessSampleResult {
        let nowUptime = ProcessInfo.processInfo.systemUptime
        let elapsedSeconds: Double? = previousSampleUptime.flatMap { prev in
            let dt = nowUptime - prev
            return dt > 0.05 ? dt : nil
        }

        let estimatedBytes = proc_listallpids(nil, 0)
        guard estimatedBytes > 0 else {
            return cached
        }

        let capacity = max(256, Int(estimatedBytes) / MemoryLayout<pid_t>.stride + 64)
        var pids = [pid_t](repeating: 0, count: capacity)
        let bufferBytes = Int32(capacity * MemoryLayout<pid_t>.stride)
        let actualBytes = pids.withUnsafeMutableBytes { rawBuf -> Int32 in
            guard let base = rawBuf.baseAddress else { return -1 }
            return proc_listallpids(base, bufferBytes)
        }
        guard actualBytes > 0 else {
            return cached
        }

        let pidCount = min(capacity, Int(actualBytes) / MemoryLayout<pid_t>.stride)
        var totalValidProcesses = 0
        var totalThreads = 0
        var nextCPUTimesNs: [pid_t: UInt64] = [:]
        nextCPUTimesNs.reserveCapacity(pidCount)

        var metrics: [ProcessMetric] = []
        metrics.reserveCapacity(min(pidCount, 128))

        let taskInfoSize = Int32(MemoryLayout<proc_taskinfo>.size)
        var nameBuf = [CChar](repeating: 0, count: 256)

        for i in 0..<pidCount {
            let pid = pids[i]
            if pid <= 0 { continue }
            totalValidProcesses += 1
            if pid == selfPID { continue }

            var taskInfo = proc_taskinfo()
            let ret = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, taskInfoSize)
            guard ret == taskInfoSize else {
                // 権限外のシステムプロセスも最低1スレッドとして概算加算
                totalThreads += 1
                continue
            }

            totalThreads += max(1, Int(taskInfo.pti_threadnum))

            let totalTicks = taskInfo.pti_total_user &+ taskInfo.pti_total_system
            let cpuTimeNs: UInt64
            if timebaseNumer == timebaseDenom {
                cpuTimeNs = totalTicks
            } else {
                let (mul, overflow) = totalTicks.multipliedReportingOverflow(by: timebaseNumer)
                cpuTimeNs = overflow
                    ? (totalTicks / timebaseDenom) &* timebaseNumer
                    : (mul / timebaseDenom)
            }
            nextCPUTimesNs[pid] = cpuTimeNs

            let cpuPercent: Double
            if let elapsedSeconds, let prevNs = previousCPUTimesNs[pid], cpuTimeNs >= prevNs {
                let deltaNs = Double(cpuTimeNs - prevNs)
                cpuPercent = min(1600.0, max(0.0, (deltaNs / (elapsedSeconds * 1_000_000_000.0)) * 100.0))
            } else {
                cpuPercent = 0.0
            }

            let rssMB = Double(taskInfo.pti_resident_size) / 1_048_576.0
            // 明らかに負荷・メモリともに極小の休眠プロセスは名前取得をスキップして高速化
            if cpuPercent < 0.05 && rssMB < 8.0 && metrics.count >= limit * 2 {
                continue
            }

            let nameLen = proc_name(pid, &nameBuf, UInt32(nameBuf.count))
            let procName: String
            if nameLen > 0 {
                let utf8Bytes = nameBuf.prefix(Int(nameLen)).map { UInt8(bitPattern: $0) }
                procName = String(decoding: utf8Bytes, as: UTF8.self)
            } else {
                procName = "pid-\(pid)"
            }

            if procName.isEmpty || procName == "DesktopTelemetry" {
                continue
            }

            metrics.append(
                ProcessMetric(
                    id: "\(pid)-\(procName)",
                    pid: pid,
                    name: procName,
                    cpuPercent: cpuPercent,
                    memoryMB: rssMB
                )
            )
        }

        previousCPUTimesNs = nextCPUTimesNs
        previousSampleUptime = nowUptime

        // 初回（CPU差分未算出）はRSS順、2回目以降はCPU%降順（同率時はRSS降順）
        if elapsedSeconds == nil {
            metrics.sort { lhs, rhs in
                if lhs.memoryMB != rhs.memoryMB { return lhs.memoryMB > rhs.memoryMB }
                return lhs.pid < rhs.pid
            }
        } else {
            metrics.sort { lhs, rhs in
                if abs(lhs.cpuPercent - rhs.cpuPercent) > 0.05 {
                    return lhs.cpuPercent > rhs.cpuPercent
                }
                if lhs.memoryMB != rhs.memoryMB { return lhs.memoryMB > rhs.memoryMB }
                return lhs.pid < rhs.pid
            }
        }

        return ProcessSampleResult(
            topProcesses: Array(metrics.prefix(limit)),
            totalProcessCount: totalValidProcesses,
            totalThreadCount: totalThreads
        )
    }

    /// 既存テスト・外部パーサー互換用ユーティリティ
    public nonisolated static func parsePSOutput(_ output: String, limit: Int) -> [ProcessMetric] {
        var results: [ProcessMetric] = []
        results.reserveCapacity(limit)

        for rawLine in output.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            guard let s1 = trimmed.firstIndex(where: { $0.isWhitespace }) else { continue }
            let pidStr = String(trimmed[..<s1])
            let r1 = trimmed[s1...].drop(while: { $0.isWhitespace })

            guard let s2 = r1.firstIndex(where: { $0.isWhitespace }) else { continue }
            let cpuStr = String(r1[..<s2])
            let r2 = r1[s2...].drop(while: { $0.isWhitespace })

            guard let s3 = r2.firstIndex(where: { $0.isWhitespace }) else { continue }
            let rssStr = String(r2[..<s3])
            let cmdRaw = r2[s3...].trimmingCharacters(in: .whitespaces)

            guard let pid = Int32(pidStr),
                  let cpu = Double(cpuStr),
                  let rssKB = Double(rssStr),
                  !cmdRaw.isEmpty else { continue }

            let baseName = URL(fileURLWithPath: cmdRaw).lastPathComponent
            if baseName == "ps" || baseName == "DesktopTelemetry" {
                continue
            }

            results.append(
                ProcessMetric(
                    id: "\(pid)-\(results.count)",
                    pid: pid,
                    name: baseName,
                    cpuPercent: cpu,
                    memoryMB: rssKB / 1024.0
                )
            )
            if results.count >= limit {
                break
            }
        }

        return results
    }
}
