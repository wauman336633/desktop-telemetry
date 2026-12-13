import Darwin
import Foundation

public actor MemoryProvider: MetricProvider {
    public nonisolated let identifier = "system.memory"

    private struct VMCounts {
        let timestamp: TimeInterval
        let faults: UInt64
        let pageins: UInt64
        let pageouts: UInt64
    }

    private var previousCounts: VMCounts?

    public init() {}

    public func sample() async -> MemoryMetrics {
        let totalBytes = ProcessInfo.processInfo.physicalMemory

        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)

        let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return MemoryMetrics(usedBytes: 0, totalBytes: totalBytes)
        }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = UInt64(pageSize)

        let active = UInt64(vmStats.active_count) * page
        let wired = UInt64(vmStats.wire_count) * page
        let compressed = UInt64(vmStats.compressor_page_count) * page
        let used = min(totalBytes, active + wired + compressed)

        let now = ProcessInfo.processInfo.systemUptime
        let curr = VMCounts(
            timestamp: now,
            faults: UInt64(vmStats.faults),
            pageins: UInt64(vmStats.pageins),
            pageouts: UInt64(vmStats.pageouts)
        )

        var faultsPerSec: Double = 0
        var pageInsPerSec: Double = 0
        var pageOutsPerSec: Double = 0

        if let prev = previousCounts {
            let dt = curr.timestamp - prev.timestamp
            if dt > 0.05 {
                let dFaults = curr.faults >= prev.faults ? Double(curr.faults - prev.faults) : 0
                let dIn = curr.pageins >= prev.pageins ? Double(curr.pageins - prev.pageins) : 0
                let dOut = curr.pageouts >= prev.pageouts ? Double(curr.pageouts - prev.pageouts) : 0
                faultsPerSec = dFaults / dt
                pageInsPerSec = dIn / dt
                pageOutsPerSec = dOut / dt
            }
        }
        previousCounts = curr

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        var mib: [Int32] = [CTL_VM, VM_SWAPUSAGE]
        let swapOK = sysctl(&mib, 2, &swap, &swapSize, nil, 0) == 0

        return MemoryMetrics(
            usedBytes: used,
            totalBytes: totalBytes,
            activeBytes: active,
            wiredBytes: wired,
            compressedBytes: compressed,
            swapUsedBytes: swapOK ? swap.xsu_used : 0,
            swapTotalBytes: swapOK ? swap.xsu_total : 0,
            faultsPerSec: faultsPerSec,
            pageInsPerSec: pageInsPerSec,
            pageOutsPerSec: pageOutsPerSec
        )
    }
}
