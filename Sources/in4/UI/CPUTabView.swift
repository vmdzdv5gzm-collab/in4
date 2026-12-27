import SwiftUI

public struct CPUTabView: View {
    @ObservedObject var engine: TelemetryEngine

    public var body: some View {
        let cpu = engine.snapshot.cpu
        let accent = In4Palette.forUsage(cpu.totalUsage, base: In4Palette.cpu)

        VStack(spacing: 10) {
            GlassCard(accentGlow: accent) {
                HStack(spacing: 14) {
                    RingGaugeView(
                        progress: cpu.totalUsage / 100.0,
                        color: accent,
                        lineWidth: 7,
                        size: 76,
                        centerText: TelemetryFormat.percent(cpu.totalUsage),
                        subtitle: "TOTAL"
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            StatBlock("User", TelemetryFormat.percent(cpu.userUsage, decimals: 1), color: In4Palette.cpu)
                            StatBlock("System", TelemetryFormat.percent(cpu.systemUsage, decimals: 1), color: In4Palette.warning)
                            StatBlock("Idle", TelemetryFormat.percent(cpu.idleUsage, decimals: 1), color: .secondary)
                        }

                        Divider().opacity(0.32)

                        KeyValueRow(
                            "Load Avg (1 · 5 · 15m)",
                            String(format: "%.2f · %.2f · %.2f", cpu.loadAverage1m, cpu.loadAverage5m, cpu.loadAverage15m)
                        )
                    }
                }

                InteractiveChartView(
                    values: engine.cpuHistory.values,
                    color: In4Palette.cpu,
                    maxValue: 100,
                    sampleInterval: engine.activeIntervalSeconds
                ) { TelemetryFormat.percent($0, decimals: 1) }
                .frame(height: 66)
                .padding(.top, 10)
            }

            if !cpu.perfGroupAverages.isEmpty {
                GlassCard(padding: 11) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Core Clusters")
                                .font(.system(size: 11.5, weight: .semibold))
                            Spacer()
                            Text("\(engine.systemInfo.physicalCoreCount) physical · \(engine.systemInfo.architecture)")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }

                        ForEach(cpu.perfGroupAverages) { group in
                            let color = group.name.lowercased().contains("eff") ? In4Palette.netDown : In4Palette.cpu
                            VStack(spacing: 4) {
                                KeyValueRow("\(group.name) Cores (\(group.coreCount))", TelemetryFormat.percent(group.usage, decimals: 1), valueColor: color)
                                MetricBar(progress: group.usage / 100.0, color: color)
                            }
                        }

                        if !cpu.cores.isEmpty {
                            HStack(alignment: .bottom, spacing: 4) {
                                ForEach(cpu.cores) { core in
                                    let c = core.perfGroupName.lowercased().contains("eff") ? In4Palette.netDown : In4Palette.cpu
                                    VStack(spacing: 2) {
                                        GeometryReader { geo in
                                            ZStack(alignment: .bottom) {
                                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                    .fill(Color.primary.opacity(0.07))
                                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                    .fill(c)
                                                    .frame(height: max(2, geo.size.height * CGFloat(min(1, core.usage / 100.0))))
                                            }
                                        }
                                        Text("\(core.id)")
                                            .font(.system(size: 8.5, weight: .medium))
                                            .foregroundStyle(.tertiary)
                                            .monospacedDigit()
                                    }
                                }
                            }
                            .frame(height: 46)
                            .padding(.top, 4)
                        }
                    }
                }
            }

            ProcessSearchCard(
                title: "Top CPU Processes",
                processes: engine.snapshot.topCPUProcesses,
                emphasizeMemory: false
            ) {
                engine.refreshNow()
            }
        }
    }
}
