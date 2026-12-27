import SwiftUI

public struct NetworkTabView: View {
    @ObservedObject var engine: TelemetryEngine
    @ObservedObject var settings: SettingsStore

    public var body: some View {
        let net = engine.snapshot.network

        VStack(spacing: 10) {
            GlassCard(accentGlow: In4Palette.netDown) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Download", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(In4Palette.netDown)
                        Text(TelemetryFormat.speed(bytesPerSec: net.downloadBytesPerSec, useBits: settings.useNetworkBits))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("Total: \(TelemetryFormat.bytes(net.totalBytesIn))")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Label("Upload", systemImage: "arrow.up.circle.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(In4Palette.netUp)
                        Text(TelemetryFormat.speed(bytesPerSec: net.uploadBytesPerSec, useBits: settings.useNetworkBits))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("Total: \(TelemetryFormat.bytes(net.totalBytesOut))")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }

                DualInteractiveChartView(
                    primary: engine.netDownHistory.values,
                    secondary: engine.netUpHistory.values,
                    primaryColor: In4Palette.netDown,
                    secondaryColor: In4Palette.netUp,
                    primaryPrefix: "↓",
                    secondaryPrefix: "↑",
                    sampleInterval: engine.activeIntervalSeconds
                ) { TelemetryFormat.speed(bytesPerSec: $0, useBits: settings.useNetworkBits) }
                .frame(height: 68)
                .padding(.top, 10)
            }

            if let wifi = net.wifi {
                GlassCard(padding: 11) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Label(wifi.ssid ?? "Wi-Fi Radio", systemImage: "wifi")
                                .font(.system(size: 11.5, weight: .semibold))
                            Spacer()
                            StatusPill("\(wifi.band) · Ch \(wifi.channel)", color: signalColor(wifi.rssi))
                        }

                        HStack(spacing: 10) {
                            StatBlock("Link Rate", "\(Int(wifi.transmitRateMbps.rounded())) Mbps", color: In4Palette.netDown)
                            StatBlock("Signal", "\(wifi.rssi) dBm", color: signalColor(wifi.rssi))
                            StatBlock("SNR", "\(wifi.rssi - wifi.noise) dB", color: .secondary)
                        }
                    }
                }
            }

            GlassCard(padding: 11) {
                VStack(spacing: 7) {
                    KeyValueRow("Active Interface", net.primaryInterface)

                    HStack {
                        Text("Local IP").font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                        Button { ProcessActions.copyToClipboard(net.localIP) } label: {
                            HStack(spacing: 4) {
                                Text(net.localIP).font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                                Image(systemName: "doc.on.doc").font(.system(size: 9)).foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    HStack {
                        Text("Public IP").font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                        if let pub = engine.publicIP {
                            Button { ProcessActions.copyToClipboard(pub) } label: {
                                HStack(spacing: 4) {
                                    Text(pub).font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                                    Image(systemName: "doc.on.doc").font(.system(size: 9)).foregroundStyle(.tertiary)
                                }
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button(engine.isFetchingPublicIP ? "Looking up…" : "Lookup") { engine.fetchPublicIP() }
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(In4Palette.cpu)
                                .buttonStyle(.plain)
                                .disabled(engine.isFetchingPublicIP)
                        }
                    }

                    HStack {
                        Text("Latency (1.1.1.1)").font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                        if let ms = engine.lastPingMs {
                            Text(String(format: "%.1f ms", ms))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(ms < 50 ? In4Palette.netDown : (ms < 120 ? In4Palette.warning : In4Palette.critical))
                        }
                        Button(engine.isPinging ? "Pinging…" : "Ping") { engine.probePing() }
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(In4Palette.cpu)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(In4Palette.cpu.opacity(0.14)))
                            .buttonStyle(.plain)
                            .disabled(engine.isPinging)
                    }

                    Divider().opacity(0.32)

                    HStack {
                        Text("Speed Units").font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                        Picker("", selection: $settings.useNetworkBits) {
                            Text("MB/s").tag(false)
                            Text("Mb/s").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 112)
                    }
                }
            }

            GlassCard(padding: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Interfaces").font(.system(size: 11.5, weight: .semibold))
                    ForEach(net.interfaces.prefix(6)) { iface in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(iface.displayName).font(.system(size: 11, weight: .semibold))
                                    Text(iface.name).font(.system(size: 9.5)).foregroundStyle(.tertiary)
                                    if iface.isPrimary { StatusPill("Primary", color: In4Palette.netDown) }
                                }
                                Text(iface.ipv4 ?? iface.ipv6 ?? "No IP")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("↓ \(TelemetryFormat.compactSpeed(bytesPerSec: iface.bytesInPerSec, useBits: settings.useNetworkBits))/s")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(In4Palette.netDown)
                                    .monospacedDigit()
                                Text("↑ \(TelemetryFormat.compactSpeed(bytesPerSec: iface.bytesOutPerSec, useBits: settings.useNetworkBits))/s")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(In4Palette.netUp)
                                    .monospacedDigit()
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    private func signalColor(_ rssi: Int) -> Color {
        if rssi >= -60 { return In4Palette.netDown }
        if rssi >= -75 { return In4Palette.warning }
        return In4Palette.critical
    }
}
