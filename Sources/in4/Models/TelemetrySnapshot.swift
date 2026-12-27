import Foundation

// MARK: - Ring Buffer

public struct RingBuffer<Element> {
    private var storage: [Element] = []
    public let capacity: Int

    public init(capacity: Int) {
        self.capacity = Swift.max(1, capacity)
        self.storage.reserveCapacity(self.capacity)
    }

    public mutating func append(_ element: Element) {
        if storage.count >= capacity {
            storage.removeFirst(storage.count - capacity + 1)
        }
        storage.append(element)
    }

    public var values: [Element] { storage }
    public var count: Int { storage.count }
}

// MARK: - Navigation & Menu Bar

public enum DashboardTab: String, CaseIterable, Identifiable, Codable {
    case overview, cpu, memory, network, disk, battery, gpu, alerts

    public var id: String { rawValue }

    public var shortTitle: String {
        switch self {
        case .overview: return "All"
        case .cpu: return "CPU"
        case .memory: return "RAM"
        case .network: return "Net"
        case .disk: return "Disk"
        case .battery: return "Power"
        case .gpu: return "GPU"
        case .alerts: return "Alerts"
        }
    }
}

public enum MenuBarMetric: String, CaseIterable, Identifiable, Codable {
    case cpu, memory, network, battery, disk, gpu

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cpu: return "CPU"
        case .memory: return "RAM"
        case .network: return "Net"
        case .battery: return "Battery"
        case .disk: return "Disk"
        case .gpu: return "GPU"
        }
    }

    public var targetTab: DashboardTab {
        switch self {
        case .cpu: return .cpu
        case .memory: return .memory
        case .network: return .network
        case .battery: return .battery
        case .disk: return .disk
        case .gpu: return .gpu
        }
    }
}

// MARK: - Static Hardware Info

public struct PerfLevelInfo: Codable, Hashable, Sendable {
    public let name: String
    public let coreCount: Int
}

public struct StaticSystemInfo: Codable, Sendable {
    public let hostName: String
    public let modelIdentifier: String
    public let chipName: String
    public let osVersion: String
    public let totalMemoryBytes: UInt64
    public let logicalCoreCount: Int
    public let physicalCoreCount: Int
    public let perfLevels: [PerfLevelInfo]
    public let architecture: String
}

// MARK: - CPU

public struct CoreUsage: Codable, Identifiable, Sendable {
    public let id: Int
    public let usage: Double
    public let perfGroupName: String
}

public struct PerfGroupUsage: Codable, Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let coreCount: Int
    public let usage: Double
}

public struct CPUMetrics: Codable, Sendable {
    public var totalUsage: Double = 0
    public var userUsage: Double = 0
    public var systemUsage: Double = 0
    public var idleUsage: Double = 100
    public var cores: [CoreUsage] = []
    public var loadAverage1m: Double = 0
    public var loadAverage5m: Double = 0
    public var loadAverage15m: Double = 0
    public var perfGroupAverages: [PerfGroupUsage] = []
}

// MARK: - Memory

public enum MemoryPressureLevel: Int, Codable, Sendable {
    case nominal = 1
    case warning = 2
    case critical = 4

    public var label: String {
        switch self {
        case .nominal: return "Normal"
        case .warning: return "Elevated"
        case .critical: return "Critical"
        }
    }
}

public struct MemoryMetrics: Codable, Sendable {
    public var totalBytes: UInt64 = 0
    public var usedBytes: UInt64 = 0
    public var appBytes: UInt64 = 0
    public var wiredBytes: UInt64 = 0
    public var compressedBytes: UInt64 = 0
    public var cachedBytes: UInt64 = 0
    public var availableBytes: UInt64 = 0
    public var swapTotalBytes: UInt64 = 0
    public var swapUsedBytes: UInt64 = 0
    public var pressure: MemoryPressureLevel = .nominal

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, Double(usedBytes) / Double(totalBytes) * 100.0)
    }
}

// MARK: - Network

public struct WiFiInfo: Codable, Sendable {
    public let ssid: String?
    public let rssi: Int
    public let noise: Int
    public let transmitRateMbps: Double
    public let channel: Int
    public let band: String
}

public struct NetworkInterfaceInfo: Codable, Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let displayName: String
    public let ipv4: String?
    public let ipv6: String?
    public let bytesInPerSec: Double
    public let bytesOutPerSec: Double
    public let isPrimary: Bool
}

public struct NetworkMetrics: Codable, Sendable {
    public var downloadBytesPerSec: Double = 0
    public var uploadBytesPerSec: Double = 0
    public var totalBytesIn: UInt64 = 0
    public var totalBytesOut: UInt64 = 0
    public var primaryInterface: String = "—"
    public var localIP: String = "—"
    public var wifi: WiFiInfo? = nil
    public var interfaces: [NetworkInterfaceInfo] = []
}

// MARK: - Disk

public struct VolumeInfo: Codable, Identifiable, Sendable {
    public var id: String { mountPoint }
    public let name: String
    public let mountPoint: String
    public let fileSystem: String
    public let totalBytes: UInt64
    public let availableBytes: UInt64
    public let usedBytes: UInt64
    public let isInternal: Bool

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, Double(usedBytes) / Double(totalBytes) * 100.0)
    }
}

public struct DiskMetrics: Codable, Sendable {
    public var readBytesPerSec: Double = 0
    public var writeBytesPerSec: Double = 0
    public var readIOPS: Double = 0
    public var writeIOPS: Double = 0
    public var totalReadBytes: UInt64 = 0
    public var totalWriteBytes: UInt64 = 0
    public var volumes: [VolumeInfo] = []
    public var ioAvailable: Bool = false
}

// MARK: - Battery, Power & Bluetooth Accessories

public struct BluetoothBatteryDevice: Codable, Identifiable, Sendable {
    public var id: String { "\(name)-\(productType)" }
    public let name: String
    public let productType: String
    public let percent: Int
    public let symbolName: String
}

public struct BatteryMetrics: Codable, Sendable {
    public var isPresent: Bool = false
    public var chargePercent: Double = 0
    public var isCharging: Bool = false
    public var isPluggedIn: Bool = false
    public var isFullyCharged: Bool = false
    public var timeRemainingMinutes: Int? = nil
    public var cycleCount: Int? = nil
    public var currentCapacityMah: Int? = nil
    public var maxCapacityMah: Int? = nil
    public var designCapacityMah: Int? = nil
    public var healthPercent: Double? = nil
    public var voltageVolts: Double? = nil
    public var amperageAmps: Double? = nil
    public var batteryPowerWatts: Double? = nil
    public var systemLoadWatts: Double? = nil
    public var wallPowerWatts: Double? = nil
    public var adapterWatts: Int? = nil
    public var temperatureC: Double? = nil
    public var condition: String = "Unknown"
    public var bluetoothDevices: [BluetoothBatteryDevice] = []

    /// Best single wattage figure representing current Mac power draw
    public var displayPowerWatts: Double? {
        systemLoadWatts ?? batteryPowerWatts ?? wallPowerWatts
    }
}

// MARK: - GPU & Sensors

public enum ThermalLevel: Int, Codable, Sendable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    public var label: String {
        switch self {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        }
    }
}

public struct SensorReading: Codable, Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let category: String
    public let value: Double
    public let unit: String
}

public struct GPUMetrics: Codable, Sendable {
    public var name: String = "Apple GPU"
    public var deviceUtilization: Double? = nil
    public var rendererUtilization: Double? = nil
    public var tilerUtilization: Double? = nil
    public var inUseMemoryBytes: UInt64? = nil
    public var allocatedMemoryBytes: UInt64? = nil
    public var thermalLevel: ThermalLevel = .nominal
    public var temperatures: [SensorReading] = []
    public var fans: [SensorReading] = []

    public var peakTempC: Double? {
        temperatures.map(\.value).max()
    }
}

// MARK: - Processes

public struct ProcessSnapshot: Codable, Identifiable, Hashable, Sendable {
    public var id: Int32 { pid }
    public let pid: Int32
    public let name: String
    public let path: String?
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let threadCount: Int32
}

// MARK: - Unified Snapshot

public struct TelemetrySnapshot: Codable, Sendable {
    public var timestamp: Date = Date()
    public var uptimeSeconds: TimeInterval = 0
    public var cpu: CPUMetrics = CPUMetrics()
    public var memory: MemoryMetrics = MemoryMetrics()
    public var network: NetworkMetrics = NetworkMetrics()
    public var disk: DiskMetrics = DiskMetrics()
    public var battery: BatteryMetrics = BatteryMetrics()
    public var gpu: GPUMetrics = GPUMetrics()
    public var topCPUProcesses: [ProcessSnapshot] = []
    public var topMemoryProcesses: [ProcessSnapshot] = []
    public var healthScore: Int = 100
    public var healthSummary: String = "All systems calm"

    public static let empty = TelemetrySnapshot()

    public func markdownSummary(system: StaticSystemInfo, useBits: Bool) -> String {
        var lines: [String] = [
            "## in4 System Snapshot — \(system.hostName)",
            "- **Hardware**: \(system.chipName) (\(system.modelIdentifier), \(system.logicalCoreCount) cores, \(TelemetryFormat.bytes(system.totalMemoryBytes)) RAM)",
            "- **OS**: \(system.osVersion) · Up \(TelemetryFormat.uptime(uptimeSeconds))",
            "- **Health**: \(healthScore)/100 (\(healthSummary))",
            "- **CPU**: \(TelemetryFormat.percent(cpu.totalUsage, decimals: 1)) (User \(TelemetryFormat.percent(cpu.userUsage)), Sys \(TelemetryFormat.percent(cpu.systemUsage))) · Load \(String(format: "%.2f / %.2f / %.2f", cpu.loadAverage1m, cpu.loadAverage5m, cpu.loadAverage15m))",
            "- **Memory**: \(TelemetryFormat.bytes(memory.usedBytes)) / \(TelemetryFormat.bytes(memory.totalBytes)) (\(TelemetryFormat.percent(memory.usedPercent))) · Swap \(TelemetryFormat.bytes(memory.swapUsedBytes)) · Pressure: \(memory.pressure.label)",
            "- **Network**: ↓ \(TelemetryFormat.speed(bytesPerSec: network.downloadBytesPerSec, useBits: useBits)) · ↑ \(TelemetryFormat.speed(bytesPerSec: network.uploadBytesPerSec, useBits: useBits)) · \(network.primaryInterface) (\(network.localIP))",
            "- **GPU & Thermal**: \(gpu.deviceUtilization.map { TelemetryFormat.percent($0) } ?? "—") · Thermal: \(gpu.thermalLevel.label)\(gpu.peakTempC.map { String(format: " · Peak %.1f°C", $0) } ?? "")"
        ]
        if battery.isPresent {
            let watts = battery.displayPowerWatts.map { String(format: " · %.1fW", $0) } ?? ""
            lines.append("- **Battery**: \(TelemetryFormat.percent(battery.chargePercent)) (\(battery.isCharging ? "Charging" : (battery.isPluggedIn ? "AC" : "Battery"))\(watts))")
        }
        if let root = disk.volumes.first(where: { $0.mountPoint == "/" }) {
            lines.append("- **Disk**: \(TelemetryFormat.bytes(root.availableBytes)) free of \(TelemetryFormat.bytes(root.totalBytes)) · R \(TelemetryFormat.speed(bytesPerSec: disk.readBytesPerSec, useBits: false)) / W \(TelemetryFormat.speed(bytesPerSec: disk.writeBytesPerSec, useBits: false))")
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Formatting Utilities

public enum TelemetryFormat {
    public static func bytes(_ value: UInt64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB", "PB"]
        var size = Double(value)
        var idx = 0
        while size >= 1024.0 && idx < units.count - 1 {
            size /= 1024.0
            idx += 1
        }
        if idx == 0 || size >= 100 { return String(format: "%.0f %@", size, units[idx]) }
        if size >= 10 { return String(format: "%.1f %@", size, units[idx]) }
        return String(format: "%.2f %@", size, units[idx])
    }

    public static func speed(bytesPerSec: Double, useBits: Bool) -> String {
        let v = max(0, bytesPerSec) * (useBits ? 8.0 : 1.0)
        let units = useBits ? ["b/s", "Kb/s", "Mb/s", "Gb/s"] : ["B/s", "KB/s", "MB/s", "GB/s"]
        let base = useBits ? 1000.0 : 1024.0
        var size = v
        var idx = 0
        while size >= base && idx < units.count - 1 {
            size /= base
            idx += 1
        }
        if idx == 0 || size >= 100 { return String(format: "%.0f %@", size, units[idx]) }
        return String(format: "%.1f %@", size, units[idx])
    }

    public static func compactSpeed(bytesPerSec: Double, useBits: Bool) -> String {
        let v = max(0, bytesPerSec) * (useBits ? 8.0 : 1.0)
        let units = useBits ? ["b", "K", "M", "G"] : ["B", "K", "M", "G"]
        let base = useBits ? 1000.0 : 1024.0
        var size = v
        var idx = 0
        while size >= base && idx < units.count - 1 {
            size /= base
            idx += 1
        }
        if idx == 0 || size >= 10 { return String(format: "%.0f%@", size, units[idx]) }
        return String(format: "%.1f%@", size, units[idx])
    }

    public static func percent(_ value: Double, decimals: Int = 0) -> String {
        let clamped = max(0, min(100, value))
        return decimals == 0 ? String(format: "%.0f%%", clamped) : String(format: "%.\(decimals)f%%", clamped)
    }

    public static func uptime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let d = total / 86_400
        let h = (total % 86_400) / 3_600
        let m = (total % 3_600) / 60
        if d > 0 { return "\(d)d \(h)h \(m)m" }
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }

    public static func duration(minutes: Int) -> String {
        let clamped = max(0, minutes)
        let h = clamped / 60
        let m = clamped % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
}
