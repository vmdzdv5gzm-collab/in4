import SwiftUI

public struct MemoryTabView: View {
    @ObservedObject var engine: TelemetryEngine

    public var body: some View {
        let mem = engine.snapshot.memory
        let total = max(1, Double(mem.totalBytes))
        let accent = mem.pressure == .nominal ? In4Palette.memory : In4Palette.forPressure(mem.pressure)

        VStack(spacing: 10) {
            GlassCard(accentGlow: accent) {
                HStack(spacing: 14) {
                    RingGaugeView(
                        progress: mem.usedPercent / 100.0,
                        color: accent,
                        lineWidth: 7,
                        size: 76,
                        centerText: TelemetryFormat.percent(mem.usedPercent),
                        subtitle: "USED"
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(TelemetryFormat.bytes(mem.usedBytes))
                                .font(.system(size: 19, weight: .bold, design: .rounded))
                                .monospacedDigit()
                            Text("of \(TelemetryFormat.bytes(mem.totalBytes))")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Spacer()
                            StatusPill(mem.pressure.label, color: In4Palette.forPressure(mem.pressure))
                        }

                        // Mathematically aligned stacked bar: App + Wired + Compressed + Cached
                        GeometryReader { geo in
                            HStack(spacing: 1.5) {
                                Rectangle().fill(In4Palette.memory).frame(width: max(0, geo.size.width * CGFloat(Double(mem.appBytes) / total)))
                                Rectangle().fill(In4Palette.gpu).frame(width: max(0, geo.size.width * CGFloat(Double(mem.wiredBytes) / total)))
                                Rectangle().fill(In4Palette.warning).frame(width: max(0, geo.size.width * CGFloat(Double(mem.compressedBytes) / total)))
                                Rectangle().fill(In4Palette.cpu).frame(width: max(0, geo.size.width * CGFloat(Double(mem.cachedBytes) / total)))
                                Spacer(minLength: 0)
                            }
                            .background(Color.primary.opacity(0.08))
                            .clipShape(Capsule())
                        }
                        .frame(height: 8)

                        HStack(spacing: 10) {
                            legend("App", In4Palette.memory)
                            legend("Wired", In4Palette.gpu)
                            legend("Compressed", In4Palette.warning)
                            legend("Cached", In4Palette.cpu)
                        }
                    }
                }

                InteractiveChartView(
                    values: engine.memoryHistory.values,
                    color: In4Palette.memory,
                    maxValue: 100,
                    sampleInterval: engine.activeIntervalSeconds
                ) { TelemetryFormat.percent($0, decimals: 1) }
                .frame(height: 62)
                .padding(.top, 10)
            }

            GlassCard(padding: 11) {
                VStack(spacing: 6) {
                    KeyValueRow("App Memory", TelemetryFormat.bytes(mem.appBytes), valueColor: In4Palette.memory)
                    KeyValueRow("Wired Memory", TelemetryFormat.bytes(mem.wiredBytes), valueColor: In4Palette.gpu)
                    KeyValueRow("Compressed", TelemetryFormat.bytes(mem.compressedBytes), valueColor: In4Palette.warning)
                    KeyValueRow("Cached Files", TelemetryFormat.bytes(mem.cachedBytes), valueColor: In4Palette.cpu)
                    Divider().opacity(0.32)
                    KeyValueRow(
                        "Swap Used",
                        mem.swapTotalBytes > 0
                            ? "\(TelemetryFormat.bytes(mem.swapUsedBytes)) / \(TelemetryFormat.bytes(mem.swapTotalBytes))"
                            : TelemetryFormat.bytes(mem.swapUsedBytes),
                        valueColor: mem.swapUsedBytes > 1_000_000_000 ? In4Palette.warning : nil
                    )
                    KeyValueRow("Available", TelemetryFormat.bytes(mem.availableBytes), valueColor: In4Palette.battery)
                }
            }

            ProcessSearchCard(
                title: "Largest Memory Consumers",
                processes: engine.snapshot.topMemoryProcesses,
                emphasizeMemory: true
            ) {
                engine.refreshNow()
            }
        }
    }

    private func legend(_ label: String, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(label).font(.system(size: 9.5)).foregroundStyle(.secondary)
        }
    }
}
