import SwiftUI

public struct OverviewTabView: View {
    @ObservedObject var engine: TelemetryEngine
    @ObservedObject var settings: SettingsStore
    @ObservedObject var router: DashboardRouter

    public var body: some View {
        let s = engine.snapshot

        VStack(spacing: 10) {
            if let latest = engine.alerts.first(where: { !$0.isDismissed }) {
                let alertColor = latest.severity == .critical ? In4Palette.critical : In4Palette.warning
                Button { router.selectedTab = .alerts } label: {
                    HStack(spacing: 8) {
                        Image(systemName: latest.severity == .critical ? "exclamationmark.triangle.fill" : "exclamationmark.circle.fill")
                            .foregroundStyle(alertColor)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(latest.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.primary)
                            Text(latest.detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(latest.valueText)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(alertColor)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(alertColor.opacity(0.12))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(alertColor.opacity(0.30), lineWidth: 0.75))
                    )
                }
                .buttonStyle(.plain)
            }

            // Primary 2x2 Bento Grid
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                bentoTile(
                    tab: .cpu,
                    icon: "cpu",
                    title: "CPU",
                    value: TelemetryFormat.percent(s.cpu.totalUsage),
                    subtitle: "User \(Int(s.cpu.userUsage))% · Sys \(Int(s.cpu.systemUsage))%",
                    color: In4Palette.forUsage(s.cpu.totalUsage, base: In4Palette.cpu),
                    values: engine.cpuHistory.values,
                    maxVal: 100
                )

                bentoTile(
                    tab: .memory,
                    icon: "memorychip",
                    title: "Memory",
                    value: TelemetryFormat.bytes(s.memory.usedBytes),
                    subtitle: "\(Int(s.memory.usedPercent))% · \(s.memory.pressure.label)",
                    color: s.memory.pressure == .nominal ? In4Palette.memory : In4Palette.forPressure(s.memory.pressure),
                    values: engine.memoryHistory.values,
                    maxVal: 100
                )

                bentoTile(
                    tab: .gpu,
                    icon: "gauge.with.dots.needle.67percent",
                    title: "GPU & Thermal",
                    value: s.gpu.deviceUtilization.map { TelemetryFormat.percent($0) } ?? s.gpu.thermalLevel.label,
                    subtitle: s.gpu.peakTempC.map { String(format: "%.0f°C peak · %@", $0, s.gpu.thermalLevel.label) } ?? "Thermal: \(s.gpu.thermalLevel.label)",
                    color: s.gpu.thermalLevel == .nominal ? In4Palette.gpu : In4Palette.forThermal(s.gpu.thermalLevel),
                    values: engine.gpuHistory.values,
                    maxVal: 100
                )

                if s.battery.isPresent {
                    bentoTile(
                        tab: .battery,
                        icon: s.battery.isCharging ? "battery.100percent.bolt" : "battery.100percent",
                        title: "Power",
                        value: TelemetryFormat.percent(s.battery.chargePercent),
                        subtitle: batterySubtitle(s.battery),
                        color: s.battery.chargePercent <= 15 && !s.battery.isPluggedIn ? In4Palette.critical : In4Palette.battery,
                        values: engine.powerHistory.values,
                        maxVal: max(18, engine.powerHistory.values.max() ?? 30)
                    )
                } else {
                    bentoTile(
                        tab: .disk,
                        icon: "internaldrive",
                        title: "Storage",
                        value: s.disk.volumes.first.map { TelemetryFormat.bytes($0.availableBytes) } ?? "—",
                        subtitle: s.disk.volumes.first.map { "Free on \($0.name)" } ?? "Disk",
                        color: In4Palette.disk,
                        values: engine.diskReadHistory.values,
                        maxVal: nil
                    )
                }
            }

            // Network & Disk live strip
            HStack(spacing: 10) {
                Button { router.selectedTab = .network } label: {
                    GlassCard(padding: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label("Network", systemImage: "network")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(s.network.localIP)
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.tertiary)
                                    .monospacedDigit()
                            }
                            HStack {
                                Text("↓ \(TelemetryFormat.speed(bytesPerSec: s.network.downloadBytesPerSec, useBits: settings.useNetworkBits))")
                                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(In4Palette.netDown)
                                    .monospacedDigit()
                                Spacer()
                                Text("↑ \(TelemetryFormat.speed(bytesPerSec: s.network.uploadBytesPerSec, useBits: settings.useNetworkBits))")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(In4Palette.netUp)
                                    .monospacedDigit()
                            }
                            ZStack {
                                SparklineView(values: engine.netUpHistory.values, color: In4Palette.netUp, lineWidth: 1.3, fillOpacity: 0.12)
                                SparklineView(values: engine.netDownHistory.values, color: In4Palette.netDown, lineWidth: 1.6, fillOpacity: 0.22)
                            }
                            .frame(height: 24)
                        }
                    }
                }
                .buttonStyle(.plain)

                Button { router.selectedTab = .disk } label: {
                    GlassCard(padding: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label("Disk", systemImage: "internaldrive")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if let root = s.disk.volumes.first(where: { $0.mountPoint == "/" }) {
                                    Text("\(TelemetryFormat.bytes(root.availableBytes)) free")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.tertiary)
                                        .monospacedDigit()
                                }
                            }
                            HStack {
                                Text("R \(TelemetryFormat.compactSpeed(bytesPerSec: s.disk.readBytesPerSec, useBits: false))/s")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(In4Palette.disk)
                                    .monospacedDigit()
                                Spacer()
                                Text("W \(TelemetryFormat.compactSpeed(bytesPerSec: s.disk.writeBytesPerSec, useBits: false))/s")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(In4Palette.cpu)
                                    .monospacedDigit()
                            }
                            SparklineView(values: engine.diskReadHistory.values, color: In4Palette.disk, lineWidth: 1.5)
                                .frame(height: 24)
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            // Top Processes Quick Glance with real icons
            GlassCard(padding: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Active Processes")
                            .font(.system(size: 11.5, weight: .semibold))
                        Spacer()
                        Button("Inspect All →") { router.selectedTab = .cpu }
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(In4Palette.cpu)
                            .buttonStyle(.plain)
                    }

                    let maxCPU = max(25, s.topCPUProcesses.first?.cpuPercent ?? 100)
                    ForEach(s.topCPUProcesses.prefix(4)) { proc in
                        ProcessRowView(process: proc, barFraction: proc.cpuPercent / maxCPU) {
                            engine.refreshNow()
                        }
                    }
                }
            }
        }
    }

    private func bentoTile(
        tab: DashboardTab,
        icon: String,
        title: String,
        value: String,
        subtitle: String,
        color: Color,
        values: [Double],
        maxVal: Double?
    ) -> some View {
        Button { router.selectedTab = tab } label: {
            GlassCard(padding: 11, accentGlow: color) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Label(title, systemImage: icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.tertiary)
                    }

                    Text(value)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    SparklineView(values: values, color: color, maxValue: maxVal, lineWidth: 1.6, fillOpacity: 0.22)
                        .frame(height: 24)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func batterySubtitle(_ b: BatteryMetrics) -> String {
        if let w = b.displayPowerWatts {
            let state = b.isCharging ? "Charging" : (b.isPluggedIn ? "AC" : "Draw")
            return String(format: "%@ · %.1fW", state, w)
        }
        if b.isCharging {
            return b.timeRemainingMinutes.map { "Charging · \(TelemetryFormat.duration(minutes: $0))" } ?? "Charging"
        }
        if b.isPluggedIn {
            return b.adapterWatts.map { "AC · \($0)W adapter" } ?? "On AC Power"
        }
        return b.timeRemainingMinutes.map { "\(TelemetryFormat.duration(minutes: $0)) left" } ?? "On Battery"
    }
}
