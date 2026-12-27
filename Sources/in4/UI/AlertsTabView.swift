import SwiftUI

public struct AlertsTabView: View {
    @ObservedObject var engine: TelemetryEngine
    @ObservedObject var settings: SettingsStore

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    public var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Smart Diagnostics").font(.system(size: 12, weight: .semibold))
                Spacer()
                if !engine.alerts.isEmpty {
                    Button("Clear All") { engine.clearAlerts() }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)

            GlassCard(padding: 9) {
                HStack(spacing: 10) {
                    StatBlock("CPU Alert", "≥\(Int(settings.cpuAlertThreshold))%", color: In4Palette.cpu)
                    StatBlock("RAM Alert", "≥\(Int(settings.memoryAlertThreshold))%", color: In4Palette.memory)
                    StatBlock("Low Bat", "≤\(Int(settings.lowBatteryThreshold))%", color: In4Palette.battery)
                    StatBlock("Low Disk", "<\(Int(settings.diskLowSpaceGB))G", color: In4Palette.disk)
                }
            }

            if engine.alerts.isEmpty {
                GlassCard(accentGlow: In4Palette.battery) {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(In4Palette.battery)
                        Text("All clear").font(.system(size: 13.5, weight: .bold))
                        Text("in4 watches CPU saturation, runaway processes, memory pressure, thermals, battery, and disk headroom automatically.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                }
            } else {
                ForEach(engine.alerts) { alert in
                    let color: Color = alert.severity == .critical ? In4Palette.critical : (alert.severity == .warning ? In4Palette.warning : In4Palette.cpu)
                    GlassCard(padding: 10) {
                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: alert.severity == .critical ? "exclamationmark.triangle.fill" : "exclamationmark.circle.fill")
                                .foregroundStyle(color)
                                .font(.system(size: 14))
                                .padding(.top, 1)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(alert.title)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(alert.isDismissed ? .secondary : .primary)
                                    Spacer()
                                    Text(alert.valueText)
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(color)
                                        .monospacedDigit()
                                }
                                Text(alert.detail).font(.system(size: 10.5)).foregroundStyle(.secondary)
                                HStack {
                                    Text(Self.timeFormatter.string(from: alert.timestamp))
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.tertiary)
                                        .monospacedDigit()
                                    Spacer()
                                    if !alert.isDismissed {
                                        Button("Dismiss") { engine.dismissAlert(alert.id) }
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                            .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .opacity(alert.isDismissed ? 0.55 : 1.0)
                }
            }
        }
    }
}
