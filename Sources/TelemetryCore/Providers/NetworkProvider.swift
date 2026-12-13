import Darwin
import Foundation

public actor NetworkProvider: MetricProvider {
    public nonisolated let identifier = "system.network"

    private struct Totals {
        let inBytes: UInt64
        let outBytes: UInt64
        let activeInterface: String
        let localIP: String
        let timestamp: Date
    }

    private var previous: Totals?

    public init() {}

    public func sample() async -> NetworkMetrics {
        let current = readTotals()
        defer { previous = current }

        guard let prev = previous else {
            return NetworkMetrics(
                downloadBytesPerSec: 0,
                uploadBytesPerSec: 0,
                totalReceivedBytes: current.inBytes,
                totalSentBytes: current.outBytes,
                activeInterface: current.activeInterface,
                localIPAddress: current.localIP
            )
        }

        let elapsed = current.timestamp.timeIntervalSince(prev.timestamp)
        guard elapsed > 0.05 else {
            return NetworkMetrics(
                downloadBytesPerSec: 0,
                uploadBytesPerSec: 0,
                totalReceivedBytes: current.inBytes,
                totalSentBytes: current.outBytes,
                activeInterface: current.activeInterface,
                localIPAddress: current.localIP
            )
        }

        let inDelta = current.inBytes >= prev.inBytes ? current.inBytes - prev.inBytes : 0
        let outDelta = current.outBytes >= prev.outBytes ? current.outBytes - prev.outBytes : 0

        return NetworkMetrics(
            downloadBytesPerSec: Double(inDelta) / elapsed,
            uploadBytesPerSec: Double(outDelta) / elapsed,
            totalReceivedBytes: current.inBytes,
            totalSentBytes: current.outBytes,
            activeInterface: current.activeInterface,
            localIPAddress: current.localIP
        )
    }

    private func readTotals() -> Totals {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let first = ifaddrPtr else {
            return Totals(inBytes: 0, outBytes: 0, activeInterface: "-", localIP: "-", timestamp: Date())
        }
        defer { freeifaddrs(first) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        var bestIF = "-"
        var bestIP = "-"

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }

            guard let addr = current.pointee.ifa_addr else { continue }
            let name = String(cString: current.pointee.ifa_name)
            if name.hasPrefix("lo") || name.hasPrefix("awdl") || name.hasPrefix("llw") {
                continue
            }

            let flags = Int32(current.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_RUNNING) != 0 else {
                continue
            }

            let family = addr.pointee.sa_family
            if family == UInt8(AF_LINK), let data = current.pointee.ifa_data {
                let ifData = data.assumingMemoryBound(to: if_data.self).pointee
                totalIn += UInt64(ifData.ifi_ibytes)
                totalOut += UInt64(ifData.ifi_obytes)
            } else if family == UInt8(AF_INET) {
                var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let status = getnameinfo(
                    addr,
                    socklen_t(addr.pointee.sa_len),
                    &hostBuffer,
                    socklen_t(hostBuffer.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                if status == 0 {
                    let ip = hostBuffer.withUnsafeBufferPointer { buf -> String in
                        guard let base = buf.baseAddress else { return "-" }
                        return String(cString: base)
                    }
                    if bestIP == "-" || name == "en0" {
                        bestIF = name
                        bestIP = ip
                    }
                }
            }
        }

        return Totals(
            inBytes: totalIn,
            outBytes: totalOut,
            activeInterface: bestIF,
            localIP: bestIP,
            timestamp: Date()
        )
    }
}
