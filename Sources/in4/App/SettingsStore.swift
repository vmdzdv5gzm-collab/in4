import Combine
import Foundation

public enum MenuBarDisplayMode: String, CaseIterable, Identifiable, Codable {
    case unifiedPill, individualItems, both

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .unifiedPill: return "Unified Pill"
        case .individualItems: return "Individual"
        case .both: return "Both"
        }
    }

    public var subtitle: String {
        switch self {
        case .unifiedPill: return "Compact notch-friendly glass pill with live metrics"
        case .individualItems: return "Separate toggleable status items per metric"
        case .both: return "Unified pill plus your chosen standalone items"
        }
    }
}

@MainActor
public final class SettingsStore: ObservableObject {
    public static let shared = SettingsStore()
    private let defaults = UserDefaults.standard

    private enum K {
        static let menuBarMode = "in4.menuBarMode"
        static let unifiedPillMetrics = "in4.unifiedPillMetrics"
        static let individualMetrics = "in4.individualMetrics"
        static let compactMenuBar = "in4.compactMenuBar"
        static let showSparklinesInMenuBar = "in4.showSparklinesInMenuBar"
        static let colorizeMenuBar = "in4.colorizeMenuBar"
        static let backgroundInterval = "in4.backgroundInterval"
        static let activeInterval = "in4.activeInterval"
        static let useNetworkBits = "in4.useNetworkBits"
        static let enableNotifications = "in4.enableNotifications"
        static let cpuAlertThreshold = "in4.cpuAlertThreshold"
        static let memoryAlertThreshold = "in4.memoryAlertThreshold"
        static let lowBatteryThreshold = "in4.lowBatteryThreshold"
        static let diskLowSpaceGB = "in4.diskLowSpaceGB"
        static let popoverPinned = "in4.popoverPinned"
        static let showFloatingHUD = "in4.showFloatingHUD"
        static let globalHotkeyEnabled = "in4.globalHotkeyEnabled"
    }

    @Published public var menuBarMode: MenuBarDisplayMode { didSet { save(menuBarMode, K.menuBarMode) } }
    @Published public var unifiedPillMetrics: [MenuBarMetric] { didSet { save(unifiedPillMetrics, K.unifiedPillMetrics) } }
    @Published public var individualMetrics: [MenuBarMetric] { didSet { save(individualMetrics, K.individualMetrics) } }
    @Published public var compactMenuBar: Bool { didSet { defaults.set(compactMenuBar, forKey: K.compactMenuBar) } }
    @Published public var showSparklinesInMenuBar: Bool { didSet { defaults.set(showSparklinesInMenuBar, forKey: K.showSparklinesInMenuBar) } }
    @Published public var colorizeMenuBar: Bool { didSet { defaults.set(colorizeMenuBar, forKey: K.colorizeMenuBar) } }
    @Published public var backgroundInterval: Double { didSet { defaults.set(backgroundInterval, forKey: K.backgroundInterval) } }
    @Published public var activeInterval: Double { didSet { defaults.set(activeInterval, forKey: K.activeInterval) } }
    @Published public var useNetworkBits: Bool { didSet { defaults.set(useNetworkBits, forKey: K.useNetworkBits) } }
    @Published public var enableNotifications: Bool { didSet { defaults.set(enableNotifications, forKey: K.enableNotifications) } }
    @Published public var cpuAlertThreshold: Double { didSet { defaults.set(cpuAlertThreshold, forKey: K.cpuAlertThreshold) } }
    @Published public var memoryAlertThreshold: Double { didSet { defaults.set(memoryAlertThreshold, forKey: K.memoryAlertThreshold) } }
    @Published public var lowBatteryThreshold: Double { didSet { defaults.set(lowBatteryThreshold, forKey: K.lowBatteryThreshold) } }
    @Published public var diskLowSpaceGB: Double { didSet { defaults.set(diskLowSpaceGB, forKey: K.diskLowSpaceGB) } }
    @Published public var popoverPinned: Bool { didSet { defaults.set(popoverPinned, forKey: K.popoverPinned) } }
    @Published public var showFloatingHUD: Bool { didSet { defaults.set(showFloatingHUD, forKey: K.showFloatingHUD) } }
    @Published public var globalHotkeyEnabled: Bool { didSet { defaults.set(globalHotkeyEnabled, forKey: K.globalHotkeyEnabled) } }

    private init() {
        let d = defaults
        menuBarMode = Self.load(MenuBarDisplayMode.self, K.menuBarMode, d) ?? .unifiedPill
        unifiedPillMetrics = Self.load([MenuBarMetric].self, K.unifiedPillMetrics, d) ?? [.cpu, .memory, .network]
        individualMetrics = Self.load([MenuBarMetric].self, K.individualMetrics, d) ?? [.cpu, .memory]
        compactMenuBar = d.object(forKey: K.compactMenuBar) as? Bool ?? true
        showSparklinesInMenuBar = d.object(forKey: K.showSparklinesInMenuBar) as? Bool ?? true
        colorizeMenuBar = d.object(forKey: K.colorizeMenuBar) as? Bool ?? true
        backgroundInterval = d.object(forKey: K.backgroundInterval) as? Double ?? 2.0
        activeInterval = d.object(forKey: K.activeInterval) as? Double ?? 1.0
        useNetworkBits = d.object(forKey: K.useNetworkBits) as? Bool ?? false
        enableNotifications = d.object(forKey: K.enableNotifications) as? Bool ?? true
        cpuAlertThreshold = d.object(forKey: K.cpuAlertThreshold) as? Double ?? 90.0
        memoryAlertThreshold = d.object(forKey: K.memoryAlertThreshold) as? Double ?? 88.0
        lowBatteryThreshold = d.object(forKey: K.lowBatteryThreshold) as? Double ?? 15.0
        diskLowSpaceGB = d.object(forKey: K.diskLowSpaceGB) as? Double ?? 15.0
        popoverPinned = d.object(forKey: K.popoverPinned) as? Bool ?? false
        showFloatingHUD = d.object(forKey: K.showFloatingHUD) as? Bool ?? false
        globalHotkeyEnabled = d.object(forKey: K.globalHotkeyEnabled) as? Bool ?? true
    }

    public func togglePillMetric(_ metric: MenuBarMetric) {
        if unifiedPillMetrics.contains(metric) {
            if unifiedPillMetrics.count > 1 { unifiedPillMetrics.removeAll { $0 == metric } }
        } else {
            unifiedPillMetrics = ordered(unifiedPillMetrics + [metric])
        }
    }

    public func toggleIndividualMetric(_ metric: MenuBarMetric) {
        if individualMetrics.contains(metric) {
            individualMetrics.removeAll { $0 == metric }
        } else {
            individualMetrics = ordered(individualMetrics + [metric])
        }
    }

    public func resetDefaults() {
        menuBarMode = .unifiedPill
        unifiedPillMetrics = [.cpu, .memory, .network]
        individualMetrics = [.cpu, .memory]
        compactMenuBar = true
        showSparklinesInMenuBar = true
        colorizeMenuBar = true
        backgroundInterval = 2.0
        activeInterval = 1.0
        useNetworkBits = false
        enableNotifications = true
        cpuAlertThreshold = 90.0
        memoryAlertThreshold = 88.0
        lowBatteryThreshold = 15.0
        diskLowSpaceGB = 15.0
        popoverPinned = false
        showFloatingHUD = false
        globalHotkeyEnabled = true
    }

    private func ordered(_ items: [MenuBarMetric]) -> [MenuBarMetric] {
        let all = MenuBarMetric.allCases
        return items.sorted { (all.firstIndex(of: $0) ?? 0) < (all.firstIndex(of: $1) ?? 0) }
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String, _ d: UserDefaults) -> T? {
        guard let data = d.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
