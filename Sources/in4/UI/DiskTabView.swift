import SwiftUI

public struct DiskTabView: View {
    @ObservedObject var engine: TelemetryEngine

    public var body: some View {
        let disk = engine.snapshot.disk

        VStack(spacing: 10) {
            GlassCard(accentGlow: In4Palette.disk) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Read", systemImage: "arrow.down.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(In4Palette.disk)
                        Text(TelemetryFormat.speed(bytesPerSec: disk.readBytesPerSec, useBits: false))
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("\(Int(disk.readIOPS.rounded())) IOPS · Boot: \(TelemetryFormat.bytes(disk.totalReadBytes))")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Label("Write", systemImage: "arrow.up.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(In4Palette.cpu)
                        Text(TelemetryFormat.speed(bytesPerSec: disk.writeBytesPerSec, useBits: false))
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("\(Int(disk.writeIOPS.rounded())) IOPS · Boot: \(TelemetryFormat.bytes(disk.totalWriteBytes))")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                DualInteractiveChartView(
                    primary: engine.diskReadHistory.values,
                    secondary: engine.diskWriteHistory.values,
                    primaryColor: In4Palette.disk,
                    secondaryColor: In4Palette.cpu,
                    primaryPrefix: "R ",
                    secondaryPrefix: "W ",
                    sampleInterval: engine.activeIntervalSeconds
                ) { TelemetryFormat.speed(bytesPerSec: $0, useBits: false) }
                .frame(height: 66)
                .padding(.top, 10)

                if !disk.ioAvailable {
                    Text("Block I/O counters are unavailable in this process context.")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 4)
                }
            }

            GlassCard(padding: 11) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Mounted Volumes").font(.system(size: 11.5, weight: .semibold))

                    if disk.volumes.isEmpty {
                        Text("No mounted volumes found.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(disk.volumes) { vol in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Image(systemName: vol.isInternal ? "internaldrive.fill" : "externaldrive.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(In4Palette.disk)
                                    Text(vol.name).font(.system(size: 12, weight: .semibold))
                                    Text(vol.mountPoint).font(.system(size: 9.5)).foregroundStyle(.tertiary)
                                    Spacer()
                                    Text("\(TelemetryFormat.bytes(vol.availableBytes)) free")
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(vol.usedPercent >= 90 ? In4Palette.critical : .primary)
                                }

                                MetricBar(progress: vol.usedPercent / 100.0, color: In4Palette.forUsage(vol.usedPercent, base: In4Palette.disk), height: 7)

                                HStack {
                                    Text("\(TelemetryFormat.bytes(vol.usedBytes)) used of \(TelemetryFormat.bytes(vol.totalBytes))")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                    Spacer()
                                    Text("\(vol.fileSystem) · \(TelemetryFormat.percent(vol.usedPercent))")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            if vol.id != disk.volumes.last?.id { Divider().opacity(0.3) }
                        }
                    }
                }
            }
        }
    }
}
