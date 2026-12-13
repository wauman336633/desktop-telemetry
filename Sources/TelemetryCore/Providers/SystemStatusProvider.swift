import Darwin
import Foundation

public struct SystemStatusProvider: MetricProvider {
    public let identifier = "system.status"

    private let cachedChipName: String
    private let cachedArch: String

    public init() {
        self.cachedChipName = Self.readSysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
        self.cachedArch = Self.readSysctlString("hw.machine") ?? "arm64"
    }

    public func sample() async -> SystemStatusMetrics {
        let info = ProcessInfo.processInfo
        let host = info.hostName.replacingOccurrences(of: ".local", with: "")
        let osVer = info.operatingSystemVersion
        let osText = "macOS \(osVer.majorVersion).\(osVer.minorVersion)"

        var loads = [Double](repeating: 0, count: 3)
        _ = getloadavg(&loads, 3)

        let thermal: String
        let elevated: Bool
        switch info.thermalState {
        case .nominal:
            thermal = "NOMINAL"
            elevated = false
        case .fair:
            thermal = "FAIR"
            elevated = false
        case .serious:
            thermal = "SERIOUS"
            elevated = true
        case .critical:
            thermal = "CRITICAL"
            elevated = true
        @unknown default:
            thermal = "UNKNOWN"
            elevated = false
        }

        return SystemStatusMetrics(
            hostName: host,
            osVersion: osText,
            uptimeSeconds: info.systemUptime,
            loadAvg1m: loads[0],
            loadAvg5m: loads[1],
            loadAvg15m: loads[2],
            thermalState: thermal,
            isThermalElevated: elevated,
            chipName: cachedChipName,
            architecture: cachedArch
        )
    }

    private static func readSysctlString(_ name: String) -> String? {
        var size: Int = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 1 else {
            return nil
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else {
            return nil
        }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        let str = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return str.isEmpty ? nil : str
    }
}
