import Darwin
import Foundation

public actor CPUProvider: MetricProvider {
    public nonisolated let identifier = "system.cpu"

    private struct CoreTicks {
        let user: UInt32
        let system: UInt32
        let idle: UInt32
        let nice: UInt32

        var userAll: UInt64 { UInt64(user) + UInt64(nice) }
        var active: UInt64 { userAll + UInt64(system) }
        var total: UInt64 { active + UInt64(idle) }
    }

    private var previousTicks: [CoreTicks] = []
    private let performanceCoreCount: Int
    private let efficiencyCoreCount: Int

    public init() {
        self.performanceCoreCount = Self.sysctlInt("hw.perflevel0.logicalcpu") ?? 0
        self.efficiencyCoreCount = Self.sysctlInt("hw.perflevel1.logicalcpu") ?? 0
    }

    public func sample() async -> CPUMetrics {
        guard let currentTicks = readCoreTicks() else {
            return CPUMetrics(
                totalUsage: 0,
                coreUsages: [],
                performanceCoreCount: performanceCoreCount,
                efficiencyCoreCount: efficiencyCoreCount
            )
        }
        defer { previousTicks = currentTicks }

        guard previousTicks.count == currentTicks.count, !currentTicks.isEmpty else {
            return CPUMetrics(
                totalUsage: 0,
                coreUsages: Array(repeating: 0, count: currentTicks.count),
                performanceCoreCount: performanceCoreCount,
                efficiencyCoreCount: efficiencyCoreCount
            )
        }

        var coreUsages: [Double] = []
        coreUsages.reserveCapacity(currentTicks.count)

        var totalUserDelta: UInt64 = 0
        var totalSystemDelta: UInt64 = 0
        var totalActiveDelta: UInt64 = 0
        var totalDelta: UInt64 = 0

        for (prev, curr) in zip(previousTicks, currentTicks) {
            let userDelta = curr.userAll >= prev.userAll ? curr.userAll - prev.userAll : 0
            let sysDelta = curr.system >= prev.system ? UInt64(curr.system - prev.system) : 0
            let activeDelta = curr.active >= prev.active ? curr.active - prev.active : 0
            let delta = curr.total >= prev.total ? curr.total - prev.total : 0

            totalUserDelta += userDelta
            totalSystemDelta += sysDelta
            totalActiveDelta += activeDelta
            totalDelta += delta

            if delta > 0 {
                let pct = min(100, max(0, (Double(activeDelta) / Double(delta)) * 100.0))
                coreUsages.append(pct)
            } else {
                coreUsages.append(0)
            }
        }

        guard totalDelta > 0 else {
            return CPUMetrics(
                totalUsage: 0,
                coreUsages: coreUsages,
                performanceCoreCount: performanceCoreCount,
                efficiencyCoreCount: efficiencyCoreCount
            )
        }

        let overall = min(100, max(0, (Double(totalActiveDelta) / Double(totalDelta)) * 100.0))
        let userPct = min(100, max(0, (Double(totalUserDelta) / Double(totalDelta)) * 100.0))
        let sysPct = min(100, max(0, (Double(totalSystemDelta) / Double(totalDelta)) * 100.0))
        let idlePct = max(0, 100.0 - overall)

        return CPUMetrics(
            totalUsage: overall,
            userUsage: userPct,
            systemUsage: sysPct,
            idleUsage: idlePct,
            coreUsages: coreUsages,
            performanceCoreCount: performanceCoreCount,
            efficiencyCoreCount: efficiencyCoreCount
        )
    }

    private func readCoreTicks() -> [CoreTicks]? {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )

        guard result == KERN_SUCCESS, let info = cpuInfo else {
            return nil
        }

        defer {
            let size = vm_size_t(Int(numCPUInfo) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        let stride = Int(CPU_STATE_MAX)
        var ticks: [CoreTicks] = []
        ticks.reserveCapacity(Int(numCPUs))

        for i in 0..<Int(numCPUs) {
            let base = i * stride
            let user = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let system = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let idle = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let nice = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            ticks.append(CoreTicks(user: user, system: system, idle: idle, nice: nice))
        }

        return ticks
    }

    private nonisolated static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0, value > 0 else {
            return nil
        }
        return Int(value)
    }
}
