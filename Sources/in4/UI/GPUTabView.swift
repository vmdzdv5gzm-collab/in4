import SwiftUI

public struct GPUTabView: View {
    @ObservedObject var engine: TelemetryEngine

    public var body: some View {
        let gpu = engine.snapshot.gpu

        VStack(spacing: 10) {
            GlassCard(accentGlow: In4Palette.gpu) {
                HStack(spacing: 14) {
                    RingGaugeView(
                        progress: (gpu.deviceUtilization ?? 0) / 100.0,
                        color: In4Palette.gpu,
                        lineWidth: 7,
                        size: 76,
                        centerText: gpu.deviceUtilization.map { TelemetryFormat.percent($0) } ?? "—",
                        subtitle: "GPU"
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(gpu.name).font(.system(size: 13.5, weight: .bold)).lineLimit(1)
                            Spacer()
                            StatusPill(gpu.thermalLevel.label, color: In4Palette.forThermal(gpu.thermalLevel))
                        }

                        HStack(spacing: 10) {
                            StatBlock("Renderer", gpu.rendererUtilization.map { TelemetryFormat.percent($0) } ?? "—", color: In4Palette.gpu)
                            StatBlock("Tiler", gpu.tilerUtilization.map { TelemetryFormat.percent($0) } ?? "—")
                            StatBlock("In Use", gpu.inUseMemoryBytes.map { TelemetryFormat.bytes($0) } ?? "—", color: In4Palette.memory)
                        }

                        if let alloc = gpu.allocatedMemoryBytes {
                            Text("Allocated GPU memory: \(TelemetryFormat.bytes(alloc))")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                                .monospacedDigit()
                        }
                    }
                }

                InteractiveChartView(
                    values: engine.gpuHistory.values,
                    color: In4Palette.gpu,
                    maxValue: 100,
                    sampleInterval: engine.activeIntervalSeconds
                ) { TelemetryFormat.percent($0, decimals: 0) }
                .frame(height: 62)
                .padding(.top, 10)
            }

            GlassCard(padding: 11) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Label("Thermal Pressure", systemImage: "thermometer.medium")
                            .font(.system(size: 11.5, weight: .semibold))
                        Spacer()
                        Text(gpu.thermalLevel.label)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(In4Palette.forThermal(gpu.thermalLevel))
                    }

                    HStack(spacing: 4) {
                        let colors: [Color] = [In4Palette.battery, In4Palette.warning, .orange, In4Palette.critical]
                        ForEach(0..<4, id: \.self) { idx in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(idx <= gpu.thermalLevel.rawValue ? colors[idx] : Color.primary.opacity(0.08))
                                .frame(height: 8)
                        }
                    }
                }
            }

            GlassCard(padding: 11) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Hardware Sensors").font(.system(size: 11.5, weight: .semibold))
                        Spacer()
                        Text("\(gpu.temperatures.count) temp · \(gpu.fans.count) fan")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }

                    if gpu.temperatures.isEmpty && gpu.fans.isEmpty {
                        Text("Die sensors unavailable in this process context. macOS thermal state above remains live.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                    } else {
                        ForEach(gpu.temperatures) { s in
                            let c: Color = s.value >= 85 ? In4Palette.critical : (s.value >= 70 ? In4Palette.warning : In4Palette.cpu)
                            HStack(spacing: 8) {
                                Text(s.name).font(.system(size: 11)).foregroundStyle(.secondary)
                                Spacer()
                                MetricBar(progress: max(0, min(1, (s.value - 20.0) / 85.0)), color: c, height: 5)
                                    .frame(width: 72)
                                Text(String(format: "%.1f %@", s.value, s.unit))
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(c)
                                    .frame(width: 52, alignment: .trailing)
                            }
                        }
                        if !gpu.fans.isEmpty {
                            Divider().opacity(0.32)
                            ForEach(gpu.fans) { f in
                                KeyValueRow(f.name, String(format: "%.0f %@", f.value, f.unit), valueColor: In4Palette.cpu)
                            }
                        }
                    }
                }
            }
        }
    }
}
