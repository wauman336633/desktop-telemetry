import Foundation
import IOKit
import IOKit.ps

public struct BatteryProvider: MetricProvider {
    public let identifier = "system.battery"

    public init() {}

    public func sample() async -> BatteryMetrics {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              !list.isEmpty else {
            return .absent
        }

        let estimateSec = IOPSGetTimeRemainingEstimate()
        let timeMins: Int?
        if estimateSec > 0, estimateSec != kIOPSTimeRemainingUnlimited, estimateSec != kIOPSTimeRemainingUnknown {
            timeMins = Int(estimateSec / 60.0)
        } else {
            timeMins = nil
        }

        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }

            let type = desc[kIOPSTypeKey as String] as? String
            if type == (kIOPSInternalBatteryType as String) || desc[kIOPSCurrentCapacityKey as String] != nil {
                let current = (desc[kIOPSCurrentCapacityKey as String] as? NSNumber)?.doubleValue ?? 0
                let maxCap = (desc[kIOPSMaxCapacityKey as String] as? NSNumber)?.doubleValue ?? 100
                let isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
                let sourceState = (desc[kIOPSPowerSourceStateKey as String] as? String) ?? ""
                let powerSource = sourceState.contains("AC") ? "AC Power" : "Battery"
                let pct = maxCap > 0 ? min(100, max(0, (current / maxCap) * 100.0)) : 0

                let smart = readSmartBatteryDetails()

                return BatteryMetrics(
                    levelPercent: pct,
                    isCharging: isCharging,
                    isPresent: true,
                    powerSource: powerSource,
                    timeRemainingMinutes: timeMins,
                    voltageVolts: smart.voltageVolts,
                    powerWatts: smart.powerWatts,
                    cycleCount: smart.cycleCount,
                    healthPercent: smart.healthPercent,
                    temperatureCelsius: smart.temperatureCelsius
                )
            }
        }

        return .absent
    }

    private struct SmartBatteryDetails {
        var voltageVolts: Double?
        var powerWatts: Double?
        var cycleCount: Int?
        var healthPercent: Double?
        var temperatureCelsius: Double?
    }

    private func readSmartBatteryDetails() -> SmartBatteryDetails {
        var details = SmartBatteryDetails()
        guard let matching = IOServiceMatching("AppleSmartBattery") else {
            return details
        }

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else {
            return details
        }
        defer { IOObjectRelease(iterator) }

        let service = IOIteratorNext(iterator)
        guard service != 0 else { return details }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        let propRes = IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0)
        guard propRes == KERN_SUCCESS,
              let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
            return details
        }

        if let mv = (dict["Voltage"] as? NSNumber)?.doubleValue, mv > 0 {
            details.voltageVolts = mv / 1000.0
        }

        if let rawAmp = (dict["InstantAmperage"] as? NSNumber)?.uint64Value, let volts = details.voltageVolts {
            let signedMa = Int64(bitPattern: rawAmp)
            let watts = (Double(signedMa) * volts) / 1000.0
            if abs(watts) <= 250.0 {
                details.powerWatts = watts
            }
        }

        if let cycles = (dict["CycleCount"] as? NSNumber)?.intValue, cycles >= 0 {
            details.cycleCount = cycles
        }

        let batteryData = dict["BatteryData"] as? [String: Any]
        let rawMax = (dict["AppleRawMaxCapacity"] as? NSNumber)?.doubleValue
            ?? (batteryData?["AppleRawMaxCapacity"] as? NSNumber)?.doubleValue
            ?? (batteryData?["FullChargeCapacity"] as? NSNumber)?.doubleValue
        let design = (dict["DesignCapacity"] as? NSNumber)?.doubleValue
            ?? (batteryData?["DesignCapacity"] as? NSNumber)?.doubleValue

        if let rawMax, let design, design > 0 {
            details.healthPercent = min(100.0, max(0.0, (rawMax / design) * 100.0))
        }

        if let rawTemp = (dict["Temperature"] as? NSNumber)?.doubleValue {
            // AppleSmartBattery Temperature は通常 0.01℃ 単位（例: 2985 -> 29.85℃）
            let celsius = rawTemp > 1000 ? rawTemp / 100.0 : rawTemp
            if celsius >= 5.0 && celsius <= 85.0 {
                details.temperatureCelsius = celsius
            }
        }

        return details
    }
}
