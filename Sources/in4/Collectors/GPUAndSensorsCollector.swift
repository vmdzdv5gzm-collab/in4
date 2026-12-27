import Darwin
import Foundation
import IOKit

public final class GPUAndSensorsCollector: @unchecked Sendable {
    private let chipName: String

    // Leak-free Unmanaged CoreFoundation bindings for IOHIDEventSystemClient
    private typealias HIDCreateFn = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
    private typealias HIDSetMatchingFn = @convention(c) (AnyObject, CFDictionary) -> Void
    private typealias HIDCopyServicesFn = @convention(c) (AnyObject) -> Unmanaged<CFArray>?
    private typealias HIDCopyPropertyFn = @convention(c) (AnyObject, CFString) -> Unmanaged<AnyObject>?
    private typealias HIDCopyEventFn = @convention(c) (AnyObject, Int64, Int32, Int64) -> Unmanaged<AnyObject>?
    private typealias HIDGetFloatFn = @convention(c) (AnyObject, UInt32) -> Double

    private let hidClient: AnyObject?
    private let hidCopyServices: HIDCopyServicesFn?
    private let hidCopyProperty: HIDCopyPropertyFn?
    private let hidCopyEvent: HIDCopyEventFn?
    private let hidGetFloat: HIDGetFloatFn?

    public init(chipName: String) {
        self.chipName = chipName

        if let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY),
           let createSym = dlsym(handle, "IOHIDEventSystemClientCreate"),
           let matchSym = dlsym(handle, "IOHIDEventSystemClientSetMatching"),
           let servicesSym = dlsym(handle, "IOHIDEventSystemClientCopyServices"),
           let propSym = dlsym(handle, "IOHIDServiceClientCopyProperty"),
           let eventSym = dlsym(handle, "IOHIDServiceClientCopyEvent"),
           let floatSym = dlsym(handle, "IOHIDEventGetFloatValue") {
            let createFn = unsafeBitCast(createSym, to: HIDCreateFn.self)
            let setMatchFn = unsafeBitCast(matchSym, to: HIDSetMatchingFn.self)
            hidCopyServices = unsafeBitCast(servicesSym, to: HIDCopyServicesFn.self)
            hidCopyProperty = unsafeBitCast(propSym, to: HIDCopyPropertyFn.self)
            hidCopyEvent = unsafeBitCast(eventSym, to: HIDCopyEventFn.self)
            hidGetFloat = unsafeBitCast(floatSym, to: HIDGetFloatFn.self)

            if let client = createFn(kCFAllocatorDefault)?.takeRetainedValue() {
                setMatchFn(client, ["PrimaryUsagePage": 0xFF00, "PrimaryUsage": 0x0005] as CFDictionary)
                self.hidClient = client
            } else {
                self.hidClient = nil
            }
        } else {
            hidClient = nil
            hidCopyServices = nil
            hidCopyProperty = nil
            hidCopyEvent = nil
            hidGetFloat = nil
        }
    }

    public func sample() -> GPUMetrics {
        var metrics = GPUMetrics()
        metrics.name = chipName
        metrics.thermalLevel = mapThermal(ProcessInfo.processInfo.thermalState)

        readGPUAccelerator(into: &metrics)

        var temps = readHIDTemperatures()
        let smc = readSMC()
        if temps.isEmpty { temps = smc.temperatures }
        metrics.temperatures = temps
        metrics.fans = smc.fans

        return metrics
    }

    private func mapThermal(_ state: ProcessInfo.ThermalState) -> ThermalLevel {
        switch state {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
    }

    private func readGPUAccelerator(into metrics: inout GPUMetrics) {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOAccelerator"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }

        var svc = IOIteratorNext(iterator)
        while svc != 0 {
            defer { IOObjectRelease(svc); svc = IOIteratorNext(iterator) }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any] else { continue }

            if let model = dict["model"] as? String, !model.isEmpty { metrics.name = model }
            if let perf = dict["PerformanceStatistics"] as? [String: Any] {
                metrics.deviceUtilization = (perf["Device Utilization %"] as? NSNumber)?.doubleValue
                metrics.rendererUtilization = (perf["Renderer Utilization %"] as? NSNumber)?.doubleValue
                metrics.tilerUtilization = (perf["Tiler Utilization %"] as? NSNumber)?.doubleValue
                metrics.inUseMemoryBytes = (perf["In use system memory"] as? NSNumber)?.uint64Value
                    ?? (perf["vramUsedBytes"] as? NSNumber)?.uint64Value
                metrics.allocatedMemoryBytes = (perf["Alloc system memory"] as? NSNumber)?.uint64Value
                    ?? (perf["vramFreeBytes"] as? NSNumber)?.uint64Value
                break
            }
        }
    }

    private func readHIDTemperatures() -> [SensorReading] {
        guard let client = hidClient,
              let copyServices = hidCopyServices,
              let copyProp = hidCopyProperty,
              let copyEvent = hidCopyEvent,
              let getFloat = hidGetFloat,
              let services = copyServices(client)?.takeRetainedValue() as? [AnyObject] else {
            return []
        }

        let tempEventType: Int64 = 15
        let tempField: UInt32 = UInt32(tempEventType) << 16
        var buckets: [String: (sum: Double, count: Int, category: String)] = [:]

        for svc in services {
            guard let rawName = copyProp(svc, "Product" as CFString)?.takeRetainedValue() as? String,
                  let event = copyEvent(svc, tempEventType, 0, 0)?.takeRetainedValue() else { continue }
            let c = getFloat(event, tempField)
            guard c > 5.0 && c < 130.0 else { continue }
            let (label, cat) = friendlySensorLabel(rawName)
            var e = buckets[label] ?? (0, 0, cat)
            e.sum += c
            e.count += 1
            buckets[label] = e
        }

        return buckets.map { label, e in
            SensorReading(name: label, category: e.category, value: e.sum / Double(e.count), unit: "°C")
        }.sorted { $0.category != $1.category ? $0.category < $1.category : $0.value > $1.value }
    }

    private func friendlySensorLabel(_ raw: String) -> (String, String) {
        let l = raw.lowercased()
        if l.contains("tdie") || l.contains("cpu") { return ("CPU Die", "Chip") }
        if l.contains("gpu") { return ("GPU Die", "Chip") }
        if l.contains("soc") || l.contains("mtr") { return ("SoC Cluster", "Chip") }
        if l.contains("nand") || l.contains("ssd") { return ("SSD NAND", "Storage") }
        if l.contains("gas gauge") || l.contains("batt") || l.contains("tbat") { return ("Battery", "Power") }
        if l.contains("palm") || l.contains("enclosure") || l.contains("skin") { return ("Chassis", "Chassis") }
        if l.contains("wifi") || l.contains("wlan") { return ("Wi-Fi", "Wireless") }
        return (raw.replacingOccurrences(of: "PMU ", with: "").trimmingCharacters(in: .whitespaces), "System")
    }

    // MARK: - ABI-Safe 80-Byte AppleSMC Reader (Fans + Fallback Temperatures)

    private func readSMC() -> (fans: [SensorReading], temperatures: [SensorReading]) {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard svc != 0 else { return ([], []) }
        defer { IOObjectRelease(svc) }

        var conn: io_connect_t = 0
        guard IOServiceOpen(svc, mach_task_self_, 0, &conn) == KERN_SUCCESS else { return ([], []) }
        defer { IOServiceClose(conn) }

        var fans: [SensorReading] = []
        if let fnum = smcRead(conn, key: "FNum"), let count = fnum.bytes.first, count > 0, count <= 8 {
            for idx in 0..<Int(count) {
                if let val = smcReadFloat(conn, key: "F\(idx)Ac"), val >= 0, val < 15000 {
                    fans.append(SensorReading(name: "Fan \(idx + 1)", category: "Cooling", value: val, unit: "RPM"))
                }
            }
        }

        let tempKeys: [(String, String, String)] = [
            ("Tp09", "CPU Core", "Chip"), ("Tp01", "CPU Cluster", "Chip"), ("TC0P", "CPU Proximity", "Chip"),
            ("Tg05", "GPU Core", "Chip"), ("TG0P", "GPU Proximity", "Chip"),
            ("TB0T", "Battery", "Power"), ("Ts0P", "Palm Rest", "Chassis")
        ]
        var temps: [SensorReading] = []
        var seen = Set<String>()
        for (key, label, cat) in tempKeys where seen.insert(label).inserted {
            if let c = smcReadFloat(conn, key: key), c > 5.0, c < 125.0 {
                temps.append(SensorReading(name: label, category: cat, value: c, unit: "°C"))
            }
        }
        return (fans, temps)
    }

    private func smcReadFloat(_ conn: io_connect_t, key: String) -> Double? {
        guard let res = smcRead(conn, key: key) else { return nil }
        let b = res.bytes
        switch res.dataType {
        case fourCC("flt ") where b.count >= 4:
            let bits = UInt32(b[0]) | (UInt32(b[1]) << 8) | (UInt32(b[2]) << 16) | (UInt32(b[3]) << 24)
            return Double(Float(bitPattern: bits))
        case fourCC("fpe2") where b.count >= 2:
            return Double((UInt16(b[0]) << 8) | UInt16(b[1])) / 4.0
        case fourCC("sp78") where b.count >= 2:
            let signed = Int16(bitPattern: (UInt16(b[0]) << 8) | UInt16(b[1]))
            return Double(signed) / 256.0
        default:
            return nil
        }
    }

    private func smcRead(_ conn: io_connect_t, key: String) -> (dataType: UInt32, bytes: [UInt8])? {
        // Exact 80-byte AppleSMC SMCKeyData_t layout
        var input = [UInt8](repeating: 0, count: 80)
        var output = [UInt8](repeating: 0, count: 80)
        writeUInt32LE(fourCC(key), into: &input, offset: 0)
        input[42] = 9 // kSMCGetKeyInfo

        var outSize = 80
        guard IOConnectCallStructMethod(conn, 2, &input, 80, &output, &outSize) == KERN_SUCCESS else { return nil }
        let dataSize = Int(readUInt32LE(output, offset: 28))
        let dataType = readUInt32LE(output, offset: 32)
        guard dataSize > 0 && dataSize <= 32 else { return nil }

        writeUInt32LE(UInt32(dataSize), into: &input, offset: 28)
        input[42] = 5 // kSMCReadKey
        output = [UInt8](repeating: 0, count: 80)
        outSize = 80
        guard IOConnectCallStructMethod(conn, 2, &input, 80, &output, &outSize) == KERN_SUCCESS else { return nil }
        return (dataType, Array(output[48..<(48 + dataSize)]))
    }

    private func fourCC(_ s: String) -> UInt32 {
        s.utf8.prefix(4).reduce(0) { ($0 << 8) | UInt32($1) }
    }

    private func writeUInt32LE(_ val: UInt32, into buf: inout [UInt8], offset: Int) {
        buf[offset] = UInt8(val & 0xFF)
        buf[offset + 1] = UInt8((val >> 8) & 0xFF)
        buf[offset + 2] = UInt8((val >> 16) & 0xFF)
        buf[offset + 3] = UInt8((val >> 24) & 0xFF)
    }

    private func readUInt32LE(_ buf: [UInt8], offset: Int) -> UInt32 {
        UInt32(buf[offset])
            | (UInt32(buf[offset + 1]) << 8)
            | (UInt32(buf[offset + 2]) << 16)
            | (UInt32(buf[offset + 3]) << 24)
    }
}
