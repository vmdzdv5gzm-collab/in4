import Foundation
import UserNotifications

public enum AlertSeverity: String, Codable, Sendable {
    case info, warning, critical
}

public enum AlertCategory: String, Codable, Sendable {
    case cpu, memory, thermal, battery, disk, process
}

public struct AlertEvent: Identifiable, Codable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let category: AlertCategory
    public let severity: AlertSeverity
    public let title: String
    public let detail: String
    public let valueText: String
    public var isDismissed: Bool

    public init(
        category: AlertCategory,
        severity: AlertSeverity,
        title: String,
        detail: String,
        valueText: String
    ) {
        self.id = UUID()
        self.timestamp = Date()
        self.category = category
        self.severity = severity
        self.title = title
        self.detail = detail
        self.valueText = valueText
        self.isDismissed = false
    }
}

@MainActor
public final class AlertEngine {
    private var lastAlertDate: [String: Date] = [:]
    private var highCPUStreak = 0
    private var runawayStreak: [Int32: Int] = [:]
    private var notificationAuthorized = false

    public func requestNotificationPermissionIfNeeded() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            Task { @MainActor in self?.notificationAuthorized = granted }
        }
    }

    public func evaluate(snapshot: TelemetrySnapshot, settings: SettingsStore) -> [AlertEvent] {
        var fired: [AlertEvent] = []
        let now = Date()

        func emit(_ key: String, cooldown: TimeInterval, notify: Bool, _ make: () -> AlertEvent) {
            if let last = lastAlertDate[key], now.timeIntervalSince(last) < cooldown { return }
            let alert = make()
            fired.append(alert)
            lastAlertDate[key] = now
            if notify { sendNotification(alert, enabled: settings.enableNotifications) }
        }

        // 1. Sustained CPU saturation
        if snapshot.cpu.totalUsage >= settings.cpuAlertThreshold {
            highCPUStreak += 1
            if highCPUStreak >= 3 {
                let top = snapshot.topCPUProcesses.first
                emit("cpu.high", cooldown: 180, notify: true) {
                    AlertEvent(
                        category: .cpu,
                        severity: snapshot.cpu.totalUsage >= 96 ? .critical : .warning,
                        title: "High CPU Usage",
                        detail: top.map { "Top: \($0.name) (\(String(format: "%.0f%%", $0.cpuPercent)))" } ?? "Sustained CPU saturation.",
                        valueText: TelemetryFormat.percent(snapshot.cpu.totalUsage)
                    )
                }
            }
        } else {
            highCPUStreak = 0
        }

        // 2. Runaway process (>150% for 4 intervals)
        var seen = Set<Int32>()
        for proc in snapshot.topCPUProcesses where proc.cpuPercent >= 150.0 {
            seen.insert(proc.pid)
            let count = (runawayStreak[proc.pid] ?? 0) + 1
            runawayStreak[proc.pid] = count
            if count >= 4 {
                emit("proc.\(proc.pid)", cooldown: 300, notify: true) {
                    AlertEvent(
                        category: .process,
                        severity: .warning,
                        title: "Runaway Process: \(proc.name)",
                        detail: "PID \(proc.pid) sustained heavy CPU load.",
                        valueText: String(format: "%.0f%%", proc.cpuPercent)
                    )
                }
            }
        }
        runawayStreak = runawayStreak.filter { seen.contains($0.key) }

        // 3. Memory pressure / high utilization
        if snapshot.memory.pressure == .critical || snapshot.memory.usedPercent >= max(92, settings.memoryAlertThreshold + 4) {
            let top = snapshot.topMemoryProcesses.first
            emit("mem.crit", cooldown: 240, notify: true) {
                AlertEvent(
                    category: .memory,
                    severity: .critical,
                    title: "Critical Memory Pressure",
                    detail: top.map { "Largest: \($0.name) (\(TelemetryFormat.bytes($0.memoryBytes)))" } ?? "Memory is critically tight.",
                    valueText: TelemetryFormat.percent(snapshot.memory.usedPercent)
                )
            }
        } else if snapshot.memory.pressure == .warning || snapshot.memory.usedPercent >= settings.memoryAlertThreshold {
            emit("mem.warn", cooldown: 300, notify: false) {
                AlertEvent(
                    category: .memory,
                    severity: .warning,
                    title: "Elevated Memory Usage",
                    detail: "Swap: \(TelemetryFormat.bytes(snapshot.memory.swapUsedBytes)).",
                    valueText: TelemetryFormat.percent(snapshot.memory.usedPercent)
                )
            }
        }

        // 4. Thermal state
        if snapshot.gpu.thermalLevel == .serious || snapshot.gpu.thermalLevel == .critical {
            emit("thermal.\(snapshot.gpu.thermalLevel.rawValue)", cooldown: 240, notify: true) {
                AlertEvent(
                    category: .thermal,
                    severity: snapshot.gpu.thermalLevel == .critical ? .critical : .warning,
                    title: "Thermal State: \(snapshot.gpu.thermalLevel.label)",
                    detail: "macOS may throttle clocks to manage heat.",
                    valueText: snapshot.gpu.thermalLevel.label
                )
            }
        }

        // 5. Low battery
        if snapshot.battery.isPresent && !snapshot.battery.isPluggedIn && snapshot.battery.chargePercent <= settings.lowBatteryThreshold {
            emit("bat.low", cooldown: 600, notify: true) {
                AlertEvent(
                    category: .battery,
                    severity: snapshot.battery.chargePercent <= 8 ? .critical : .warning,
                    title: "Low Battery",
                    detail: "Connect power soon.",
                    valueText: TelemetryFormat.percent(snapshot.battery.chargePercent)
                )
            }
        }

        // 6. Low root disk space
        if let root = snapshot.disk.volumes.first(where: { $0.mountPoint == "/" }) {
            let freeGB = Double(root.availableBytes) / 1_000_000_000.0
            if freeGB < settings.diskLowSpaceGB {
                emit("disk.low", cooldown: 1800, notify: true) {
                    AlertEvent(
                        category: .disk,
                        severity: freeGB < 5 ? .critical : .warning,
                        title: "Low Disk Space",
                        detail: "\(root.name) has less than \(Int(settings.diskLowSpaceGB)) GB free.",
                        valueText: TelemetryFormat.bytes(root.availableBytes)
                    )
                }
            }
        }

        return fired
    }

    private func sendNotification(_ alert: AlertEvent, enabled: Bool) {
        guard enabled, notificationAuthorized, Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "in4 — \(alert.title)"
        content.body = "\(alert.valueText) · \(alert.detail)"
        content.sound = alert.severity == .critical ? .defaultCritical : .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: alert.id.uuidString, content: content, trigger: nil))
    }
}
