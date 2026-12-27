import SwiftUI

public struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var launchManager = LaunchAtLoginManager.shared
    @ObservedObject var engine: TelemetryEngine

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    In4Mark(size: 16)
                    Text("in4 Settings")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                    Spacer()
                    Button("Reset Defaults") { settings.resetDefaults() }
                        .font(.system(size: 11))
                }

                GroupBox("Menu Bar & HUD") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Display Mode", selection: $settings.menuBarMode) {
                            ForEach(MenuBarDisplayMode.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)

                        Text(settings.menuBarMode.subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)

                        if settings.menuBarMode != .individualItems {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Unified Pill Metrics").font(.system(size: 11.5, weight: .semibold))
                                HStack(spacing: 6) {
                                    ForEach(MenuBarMetric.allCases) { metric in
                                        Button(metric.title) { settings.togglePillMetric(metric) }
                                            .buttonStyle(.borderedProminent)
                                            .tint(settings.unifiedPillMetrics.contains(metric) ? In4Palette.cpu : Color.gray.opacity(0.3))
                                            .controlSize(.small)
                                    }
                                }
                            }
                        }

                        if settings.menuBarMode != .unifiedPill {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Standalone Menu Bar Items").font(.system(size: 11.5, weight: .semibold))
                                HStack(spacing: 6) {
                                    ForEach(MenuBarMetric.allCases) { metric in
                                        Button(metric.title) { settings.toggleIndividualMetric(metric) }
                                            .buttonStyle(.borderedProminent)
                                            .tint(settings.individualMetrics.contains(metric) ? In4Palette.memory : Color.gray.opacity(0.3))
                                            .controlSize(.small)
                                    }
                                }
                            }
                        }

                        Divider()

                        Toggle("Compact notch-friendly menu bar style", isOn: $settings.compactMenuBar)
                        Toggle("Show mini sparklines in menu bar", isOn: $settings.showSparklinesInMenuBar)
                        Toggle("Colorize status dots and sparklines", isOn: $settings.colorizeMenuBar)
                        Toggle("Show network speed in bits (Mb/s)", isOn: $settings.useNetworkBits)
                        Toggle("Show always-on-top Floating Mini HUD", isOn: $settings.showFloatingHUD)
                    }
                    .padding(6)
                }

                GroupBox("Sampling, Shortcuts & Startup") {
                    VStack(alignment: .leading, spacing: 9) {
                        sliderRow("Dashboard / HUD interval", value: $settings.activeInterval, range: 0.5...3.0, step: 0.5, text: String(format: "%.1fs", settings.activeInterval))
                        sliderRow("Background interval", value: $settings.backgroundInterval, range: 1.0...10.0, step: 0.5, text: String(format: "%.1fs", settings.backgroundInterval))

                        Divider()

                        Toggle("Global keyboard shortcut (⌃⌥I) to toggle dashboard", isOn: $settings.globalHotkeyEnabled)
                        Toggle("Launch in4 at login", isOn: Binding(
                            get: { launchManager.isEnabled },
                            set: { launchManager.setEnabled($0) }
                        ))
                        if let err = launchManager.lastError {
                            Text(err).font(.system(size: 10)).foregroundStyle(In4Palette.warning)
                        }
                    }
                    .padding(6)
                }

                GroupBox("Smart Alert Thresholds") {
                    VStack(alignment: .leading, spacing: 9) {
                        Toggle("Send macOS notifications for alerts", isOn: $settings.enableNotifications)
                        sliderRow("Sustained CPU warning", value: $settings.cpuAlertThreshold, range: 65...98, step: 1, text: "\(Int(settings.cpuAlertThreshold))%")
                        sliderRow("Memory usage warning", value: $settings.memoryAlertThreshold, range: 65...96, step: 1, text: "\(Int(settings.memoryAlertThreshold))%")
                        sliderRow("Low battery alert", value: $settings.lowBatteryThreshold, range: 5...35, step: 1, text: "\(Int(settings.lowBatteryThreshold))%")
                        sliderRow("Low disk space alert", value: $settings.diskLowSpaceGB, range: 5...100, step: 5, text: "\(Int(settings.diskLowSpaceGB)) GB")
                    }
                    .padding(6)
                }

                HStack {
                    Button("Copy System Summary") { engine.copySystemSummary() }
                    Spacer()
                    Button("Export Snapshot JSON…") { engine.exportSnapshotJSON() }
                }
            }
            .padding(16)
        }
        .frame(width: 510, height: 575)
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, text: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Slider(value: value, in: range, step: step).frame(width: 145)
            Text(text).monospacedDigit().frame(width: 44, alignment: .trailing)
        }
    }
}
