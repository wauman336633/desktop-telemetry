import Foundation
import IOKit

public struct GPUProvider: MetricProvider {
    public let identifier = "system.gpu"

    public init() {}

    public func sample() async -> GPUMetrics {
        guard let matching = IOServiceMatching("IOAccelerator") else {
            return .unavailable
        }

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else {
            return .unavailable
        }
        defer { IOObjectRelease(iterator) }

        var maxUtilization: Double?
        var maxRenderer: Double?
        var maxTiler: Double?
        var inUseMemory: UInt64 = 0
        var allocMemory: UInt64 = 0

        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }

            var propertiesRef: Unmanaged<CFMutableDictionary>?
            let propResult = IORegistryEntryCreateCFProperties(service, &propertiesRef, kCFAllocatorDefault, 0)
            guard propResult == KERN_SUCCESS,
                  let dict = propertiesRef?.takeRetainedValue() as? [String: Any],
                  let stats = dict["PerformanceStatistics"] as? [String: Any] else {
                continue
            }

            if let num = stats["Device Utilization %"] as? NSNumber {
                let val = min(100, max(0, num.doubleValue))
                maxUtilization = max(maxUtilization ?? 0, val)
            } else if let num = stats["GPU Activity(%)"] as? NSNumber {
                let val = min(100, max(0, num.doubleValue))
                maxUtilization = max(maxUtilization ?? 0, val)
            }

            if let num = stats["Renderer Utilization %"] as? NSNumber {
                let val = min(100, max(0, num.doubleValue))
                maxRenderer = max(maxRenderer ?? 0, val)
                if maxUtilization == nil {
                    maxUtilization = val
                }
            }

            if let num = stats["Tiler Utilization %"] as? NSNumber {
                let val = min(100, max(0, num.doubleValue))
                maxTiler = max(maxTiler ?? 0, val)
            }

            if let num = stats["In use system memory"] as? NSNumber {
                inUseMemory = max(inUseMemory, num.uint64Value)
            }
            if let num = stats["Alloc system memory"] as? NSNumber {
                allocMemory = max(allocMemory, num.uint64Value)
            }
        }

        if let usage = maxUtilization {
            return GPUMetrics(
                usagePercent: usage,
                available: true,
                rendererPercent: maxRenderer,
                tilerPercent: maxTiler,
                inUseMemoryBytes: inUseMemory,
                allocatedMemoryBytes: allocMemory
            )
        }
        return .unavailable
    }
}
