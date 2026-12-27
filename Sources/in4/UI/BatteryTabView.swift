import SwiftUI

public struct BatteryTabView: View {
    @ObservedObject var engine: TelemetryEngine

    public var body: some View {
        let bat = engine.snapshot.battery

        VStack(spacing: 10) {
            if !bat.isPresent {
                GlassCard(accentGlow: In4Palette.battery) {
                    VStack(spacing: 8) {
                        Image(systemName: "bolt.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(In4Palette.battery)
                        Text("Powered by AC").font(.system(size: 14, weight: .bold))
                        Text("Desktop Mac (\(engine.systemInfo.modelIdentifier)) — no internal battery present.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                }
            } else {
                let accent = batColor(bat)
                GlassCard(accentGlow: accent) {
                    HStack(spacing: 14) {
                        RingGaugeView(
                            progress: bat.chargePercent / 100.0,
                            color: accent,
                            lineWidth: 7,
                            size: 76,
                            centerText: TelemetryFormat.percent(bat.chargePercent),
                            subtitle: bat.isCharging ? "CHARGING" : (bat.isPluggedIn ? "AC" : "BATTERY")
                        )

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(bat.isCharging ? "Charging" : (bat.isFullyCharged ? "Fully Charged" : (bat.isPluggedIn ? "On Power Adapter" : "On Battery")))
                                    .font(.system(size: 13.5, weight: .bold))
                                Spacer()
                                StatusPill(bat.condition, color: bat.condition == "Normal" || bat.condition == "Good" ? In4Palette.battery : In4Palette.warning)
                            }

                            if let mins = bat.timeRemainingMinutes {
                                Text(bat.isCharging
                                     ? "Estimated \(TelemetryFormat.duration(minutes: mins)) until full"
                                     : "Estimated \(TelemetryFormat.duration(minutes: mins)) remaining")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                            }

                            HStack(spacing: 10) {
                                if let w = bat.displayPowerWatts {
                                    StatBlock("System Draw", String(format: "%.1f W", w), color: In4Palette.battery)
                                }
                                if let t = bat.temperatureC {
                                    StatBlock("Temp", String(format: "%.1f °C", t))
                                }
                                if let c = bat.cycleCount {
                                    StatBlock("Cycles", "\(c)")
                                }
                            }
                            .padding(.top, 2)
                        }
                    }

                    if engine.powerHistory.count >= 2 {
                        InteractiveChartView(
                            values: engine.powerHistory.values,
                            color: In4Palette.battery,
                            sampleInterval: engine.activeIntervalSeconds
                        ) { String(format: "%.1f W", $0) }
                        .frame(height: 58)
                        .padding(.top, 10)
                    }
                }

                GlassCard(padding: 11) {
                    VStack(spacing: 8) {
                        // Current Capacity
                        VStack(spacing: 4) {
                            KeyValueRow(
                                "Current Capacity",
                                currentCapacityText(bat),
                                valueColor: accent
                            )
                            MetricBar(progress: currentCapacityProgress(bat), color: accent)
                        }

                        // Max Capacity (Health)
                        VStack(spacing: 4) {
                            let healthColor = (bat.healthPercent ?? 100) >= 80 ? In4Palette.battery : In4Palette.warning
                            KeyValueRow(
                                "Max Capacity",
                                maxCapacityText(bat),
                                valueColor: healthColor
                            )
                            if let health = bat.healthPercent {
                                MetricBar(progress: health / 100.0, color: healthColor)
                            }
                        }

                        if let design = bat.designCapacityMah {
                            KeyValueRow("Design Capacity", "\(design.formatted()) mAh")
                        }

                        Divider().opacity(0.32)

                        if let load = bat.systemLoadWatts {
                            KeyValueRow("Total System Load", String(format: "%.1f W", load), valueColor: In4Palette.cpu)
                        }
                        if let wall = bat.wallPowerWatts {
                            KeyValueRow("Wall Adapter Input", String(format: "%.1f W", wall), valueColor: In4Palette.battery)
                        }
                        if let v = bat.voltageVolts, let a = bat.amperageAmps {
                            KeyValueRow("Battery Electrical", String(format: "%.2f V · %+.2f A", v, a))
                        }
                        if let adapter = bat.adapterWatts {
                            KeyValueRow("Connected Adapter", "\(adapter) W")
                        }
                    }
                }
            }

            if !bat.bluetoothDevices.isEmpty {
                GlassCard(padding: 11) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Bluetooth Accessories")
                            .font(.system(size: 11.5, weight: .semibold))
                        ForEach(bat.bluetoothDevices) { dev in
                            HStack(spacing: 8) {
                                Image(systemName: dev.symbolName)
                                    .font(.system(size: 12))
                                    .foregroundStyle(In4Palette.cpu)
                                    .frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(dev.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                                    Text(dev.productType).font(.system(size: 9.5)).foregroundStyle(.tertiary)
                                }
                                Spacer()
                                MetricBar(
                                    progress: Double(dev.percent) / 100.0,
                                    color: dev.percent <= 20 ? In4Palette.critical : In4Palette.battery,
                                    height: 5
                                )
                                .frame(width: 58)
                                Text("\(dev.percent)%")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .frame(width: 34, alignment: .trailing)
                            }
                        }
                    }
                }
            }
        }
    }

    private func currentCapacityText(_ bat: BatteryMetrics) -> String {
        if let cur = bat.currentCapacityMah {
            let wh = bat.voltageVolts.map { String(format: " · %.1f Wh", Double(cur) * $0 / 1000.0) } ?? ""
            return "\(cur.formatted()) mAh\(wh)"
        }
        return TelemetryFormat.percent(bat.chargePercent)
    }

    private func currentCapacityProgress(_ bat: BatteryMetrics) -> Double {
        if let cur = bat.currentCapacityMah, let maxC = bat.maxCapacityMah, maxC > 0 {
            return min(1, max(0, Double(cur) / Double(maxC)))
        }
        return bat.chargePercent / 100.0
    }

    private func maxCapacityText(_ bat: BatteryMetrics) -> String {
        switch (bat.maxCapacityMah, bat.healthPercent) {
        case let (maxC?, health?):
            return "\(maxC.formatted()) mAh (\(TelemetryFormat.percent(health, decimals: 1)))"
        case let (maxC?, nil):
            return "\(maxC.formatted()) mAh"
        case let (nil, health?):
            return TelemetryFormat.percent(health, decimals: 1)
        case (nil, nil):
            return "—"
        }
    }

    private func batColor(_ bat: BatteryMetrics) -> Color {
        if bat.isCharging { return In4Palette.battery }
        if bat.chargePercent <= 15 { return In4Palette.critical }
        if bat.chargePercent <= 30 { return In4Palette.warning }
        return In4Palette.battery
    }
}
