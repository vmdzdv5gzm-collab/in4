import Foundation
import IOKit
import IOKit.ps

public final class BatteryCollector: @unchecked Sendable {
    public func sample() -> BatteryMetrics {
        var metrics = BatteryMetrics()

        // 1. High-level IOPowerSources
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
            for src in sources {
                guard let desc = IOPSGetPowerSourceDescription(blob, src)?.takeUnretainedValue() as? [String: Any],
                      (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
                metrics.isPresent = true
                if let cur = desc[kIOPSCurrentCapacityKey] as? Double,
                   let maxC = desc[kIOPSMaxCapacityKey] as? Double, maxC > 0 {
                    metrics.chargePercent = min(100, max(0, (cur / maxC) * 100.0))
                }
                metrics.isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
                metrics.isPluggedIn = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
                metrics.isFullyCharged = (desc[kIOPSIsChargedKey] as? Bool) ?? false

                if !metrics.isPluggedIn, let mins = desc[kIOPSTimeToEmptyKey] as? Int, mins > 0 {
                    metrics.timeRemainingMinutes = mins
                } else if metrics.isCharging, let mins = desc[kIOPSTimeToFullChargeKey] as? Int, mins > 0 {
                    metrics.timeRemainingMinutes = mins
                }
                if let health = desc[kIOPSBatteryHealthKey] as? String { metrics.condition = health }
                break
            }
        }

        // 2. AppleSmartBattery + Apple Silicon PowerTelemetryData
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if svc != 0 {
            defer { IOObjectRelease(svc) }
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = props?.takeRetainedValue() as? [String: Any] {
                if !metrics.isPresent { metrics.isPresent = (dict["BatteryInstalled"] as? Bool) ?? false }
                let batData = dict["BatteryData"] as? [String: Any]
                metrics.cycleCount = (dict["CycleCount"] as? NSNumber)?.intValue
                    ?? (batData?["CycleCount"] as? NSNumber)?.intValue

                func intVal(_ d: [String: Any]?, _ key: String) -> Int? {
                    (d?[key] as? NSNumber)?.intValue
                }

                // On Apple Silicon, MaxCapacity/CurrentCapacity are percentages (0..100), while Raw/Nominal/Design are mAh (> 200)
                let maxCapMah = [
                    intVal(dict, "AppleRawMaxCapacity"),
                    intVal(dict, "NominalChargeCapacity"),
                    intVal(batData, "AppleRawMaxCapacity"),
                    intVal(batData, "NominalChargeCapacity"),
                    intVal(dict, "MaxCapacity").flatMap { $0 > 200 ? $0 : nil }
                ].compactMap { $0 }.first(where: { $0 > 200 })

                let designCapMah = [
                    intVal(dict, "DesignCapacity"),
                    intVal(batData, "DesignCapacity")
                ].compactMap { $0 }.first(where: { $0 > 200 })

                let rawCurMah = [
                    intVal(dict, "AppleRawCurrentCapacity"),
                    intVal(batData, "AppleRawCurrentCapacity"),
                    intVal(dict, "CurrentCapacity").flatMap { $0 > 200 ? $0 : nil }
                ].compactMap { $0 }.first(where: { $0 >= 0 })

                let curCapMah: Int? = rawCurMah ?? maxCapMah.map { maxC in
                    Int((Double(maxC) * metrics.chargePercent / 100.0).rounded())
                }

                metrics.currentCapacityMah = curCapMah
                metrics.maxCapacityMah = maxCapMah
                metrics.designCapacityMah = designCapMah

                if let m = maxCapMah, let d = designCapMah, d > 0 {
                    metrics.healthPercent = min(100, (Double(m) / Double(d)) * 100.0)
                } else if let pct = (dict["MaxCapacity"] as? NSNumber)?.doubleValue, pct > 0, pct <= 100 {
                    metrics.healthPercent = pct
                }

                if let mv = (dict["Voltage"] as? NSNumber)?.doubleValue, mv > 0 {
                    metrics.voltageVolts = mv / 1000.0
                }
                if let ma = (dict["InstantAmperage"] as? NSNumber)?.int64Value ?? (dict["Amperage"] as? NSNumber)?.int64Value {
                    let amps = Double(ma) / 1000.0
                    metrics.amperageAmps = amps
                    if let v = metrics.voltageVolts { metrics.batteryPowerWatts = abs(v * amps) }
                }

                // Apple Silicon PowerTelemetryData exposes true total SystemLoad & SystemPowerIn (mW)
                if let telemetry = dict["PowerTelemetryData"] as? [String: Any] {
                    if let loadMw = (telemetry["SystemLoad"] as? NSNumber)?.doubleValue, loadMw > 0 {
                        metrics.systemLoadWatts = loadMw / 1000.0
                    }
                    if let wallMw = (telemetry["SystemPowerIn"] as? NSNumber)?.doubleValue, wallMw > 0 {
                        metrics.wallPowerWatts = wallMw / 1000.0
                    }
                }

                if let adapter = dict["AdapterDetails"] as? [String: Any],
                   let watts = (adapter["Watts"] as? NSNumber)?.intValue {
                    metrics.adapterWatts = watts
                }

                if let rawTemp = (dict["Temperature"] as? NSNumber)?.doubleValue, rawTemp > 0 {
                    if rawTemp >= 2500 && rawTemp <= 4200 {
                        metrics.temperatureC = (rawTemp / 10.0) - 273.15
                    } else if rawTemp > 10 && rawTemp < 95 {
                        metrics.temperatureC = rawTemp
                    }
                }

                if metrics.condition == "Unknown" {
                    if (dict["PermanentFailureStatus"] as? Int ?? 0) != 0 {
                        metrics.condition = "Service"
                    } else if let h = metrics.healthPercent {
                        metrics.condition = h >= 80 ? "Normal" : "Service"
                    }
                }
                if !metrics.isPluggedIn { metrics.isPluggedIn = (dict["ExternalConnected"] as? Bool) ?? false }
                if !metrics.isCharging { metrics.isCharging = (dict["IsCharging"] as? Bool) ?? false }
                if metrics.chargePercent == 0, let c = curCapMah, let m = maxCapMah, m > 0 {
                    metrics.chargePercent = min(100, max(0, Double(c) / Double(m) * 100.0))
                }
            }
        }

        // 3. Bluetooth HID peripheral batteries (Magic Mouse, Keyboard, Trackpad, etc.)
        metrics.bluetoothDevices = readBluetoothBatteries()
        return metrics
    }

    private func readBluetoothBatteries() -> [BluetoothBatteryDevice] {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("AppleDeviceManagementHIDEventService"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var seen = Set<String>()
        var devices: [BluetoothBatteryDevice] = []
        var svc = IOIteratorNext(iterator)
        while svc != 0 {
            defer { IOObjectRelease(svc); svc = IOIteratorNext(iterator) }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any],
                  let pct = (dict["BatteryPercent"] as? NSNumber)?.intValue,
                  pct >= 0 && pct <= 100 else { continue }

            let name = (dict["Product"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Bluetooth Device"
            guard seen.insert(name).inserted else { continue }

            let lower = name.lowercased()
            let (kind, symbol): (String, String) = {
                if lower.contains("mouse") { return ("Mouse", "computermouse") }
                if lower.contains("keyboard") { return ("Keyboard", "keyboard") }
                if lower.contains("trackpad") { return ("Trackpad", "rectangle.and.hand.point.up.left") }
                if lower.contains("airpods") || lower.contains("headphone") || lower.contains("beats") { return ("Audio", "airpodspro") }
                return ("Accessory", "dot.radiowaves.left.and.right")
            }()
            devices.append(BluetoothBatteryDevice(name: name, productType: kind, percent: pct, symbolName: symbol))
        }
        return devices.sorted { $0.name < $1.name }
    }
}
