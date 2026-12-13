import Foundation
import IOKit

public actor DiskProvider: MetricProvider {
    public nonisolated let identifier = "system.disk"

    private struct IOSample {
        let timestamp: TimeInterval
        let readBytes: UInt64
        let writeBytes: UInt64
        let readOps: UInt64
        let writeOps: UInt64
    }

    private var previousIO: IOSample?

    public init() {}

    public func sample() async -> DiskMetrics {
        let capacity = readVolumeCapacity()
        let currentIO = readBlockStorageIO()

        var readBps: Double = 0
        var writeBps: Double = 0
        var readIOPS: Double = 0
        var writeIOPS: Double = 0

        if let prev = previousIO, let curr = currentIO {
            let dt = curr.timestamp - prev.timestamp
            if dt > 0.05 {
                let dRead = curr.readBytes >= prev.readBytes ? Double(curr.readBytes - prev.readBytes) : 0
                let dWrite = curr.writeBytes >= prev.writeBytes ? Double(curr.writeBytes - prev.writeBytes) : 0
                let dReadOps = curr.readOps >= prev.readOps ? Double(curr.readOps - prev.readOps) : 0
                let dWriteOps = curr.writeOps >= prev.writeOps ? Double(curr.writeOps - prev.writeOps) : 0

                readBps = dRead / dt
                writeBps = dWrite / dt
                readIOPS = dReadOps / dt
                writeIOPS = dWriteOps / dt
            }
        }

        if let currentIO {
            previousIO = currentIO
        }

        return DiskMetrics(
            usedBytes: capacity.usedBytes,
            totalBytes: capacity.totalBytes,
            readBytesPerSec: readBps,
            writeBytesPerSec: writeBps,
            readIOPS: readIOPS,
            writeIOPS: writeIOPS,
            totalReadBytes: currentIO?.readBytes ?? 0,
            totalWriteBytes: currentIO?.writeBytes ?? 0
        )
    }

    private func readVolumeCapacity() -> (usedBytes: UInt64, totalBytes: UInt64) {
        let rootURL = URL(fileURLWithPath: "/")
        do {
            let values = try rootURL.resourceValues(forKeys: [
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
                .volumeAvailableCapacityKey
            ])
            guard let total = values.volumeTotalCapacity, total > 0 else {
                return (0, 0)
            }

            let available: Int64
            if let important = values.volumeAvailableCapacityForImportantUsage {
                available = important
            } else if let basic = values.volumeAvailableCapacity {
                available = Int64(basic)
            } else {
                available = 0
            }

            let totalU64 = UInt64(total)
            let availU64 = UInt64(max(0, available))
            let usedU64 = totalU64 >= availU64 ? (totalU64 - availU64) : 0
            return (usedU64, totalU64)
        } catch {
            return (0, 0)
        }
    }

    private func readBlockStorageIO() -> IOSample? {
        guard let matching = IOServiceMatching("IOBlockStorageDriver") else {
            return nil
        }

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var totalReadBytes: UInt64 = 0
        var totalWriteBytes: UInt64 = 0
        var totalReadOps: UInt64 = 0
        var totalWriteOps: UInt64 = 0
        var foundAny = false

        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }

            var propsRef: Unmanaged<CFMutableDictionary>?
            let propRes = IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0)
            guard propRes == KERN_SUCCESS,
                  let dict = propsRef?.takeRetainedValue() as? [String: Any],
                  let stats = dict["Statistics"] as? [String: Any] else {
                continue
            }

            foundAny = true
            if let rb = stats["Bytes (Read)"] as? NSNumber {
                totalReadBytes &+= rb.uint64Value
            }
            if let wb = stats["Bytes (Write)"] as? NSNumber {
                totalWriteBytes &+= wb.uint64Value
            }
            if let ro = stats["Operations (Read)"] as? NSNumber {
                totalReadOps &+= ro.uint64Value
            }
            if let wo = stats["Operations (Write)"] as? NSNumber {
                totalWriteOps &+= wo.uint64Value
            }
        }

        guard foundAny else { return nil }
        return IOSample(
            timestamp: ProcessInfo.processInfo.systemUptime,
            readBytes: totalReadBytes,
            writeBytes: totalWriteBytes,
            readOps: totalReadOps,
            writeOps: totalWriteOps
        )
    }
}
