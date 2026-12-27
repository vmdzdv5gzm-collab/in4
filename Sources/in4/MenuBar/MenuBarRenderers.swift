import AppKit
import Foundation

@MainActor
public enum MenuBarRenderers {
    private static let compactFont = NSFont.monospacedDigitSystemFont(ofSize: 11.0, weight: .semibold)
    private static let stackedValFont = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
    private static let labelFont = NSFont.systemFont(ofSize: 8.0, weight: .bold)
    private static let netStackFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .semibold)

    private struct MetricChip {
        let dotColor: NSColor
        let label: String
        let compactValue: String
        let value: String
        let secondaryValue: String?
        let minCompactWidth: CGFloat
        let minStackedWidth: CGFloat
    }

    public static func renderUnifiedPill(
        snapshot: TelemetrySnapshot,
        metrics: [MenuBarMetric],
        cpuHistory: [Double],
        activeAlerts: Int,
        settings: SettingsStore,
        isDarkMenuBar: Bool
    ) -> NSImage {
        let height: CGFloat = 22.0
        let compact = settings.compactMenuBar
        let padX: CGFloat = 6.5
        let chipGap: CGFloat = compact ? 6.5 : 8.0
        let showSpark = settings.showSparklinesInMenuBar && cpuHistory.count >= 2 && metrics.contains(.cpu)
        let sparkW: CGFloat = showSpark ? 18.0 : 0.0
        let emblemW: CGFloat = 11.0
        let alertSpace: CGFloat = activeAlerts > 0 ? 7.0 : 0.0

        let fgPrimary = isDarkMenuBar ? NSColor(white: 0.96, alpha: 0.96) : NSColor(white: 0.08, alpha: 0.95)
        let fgSecondary = isDarkMenuBar ? NSColor(white: 0.80, alpha: 0.70) : NSColor(white: 0.28, alpha: 0.72)
        let pillFill = isDarkMenuBar ? NSColor(white: 1.0, alpha: 0.11) : NSColor(white: 0.0, alpha: 0.065)
        let pillBorder = isDarkMenuBar ? NSColor(white: 1.0, alpha: 0.19) : NSColor(white: 0.0, alpha: 0.12)
        let dividerColor = isDarkMenuBar ? NSColor(white: 1.0, alpha: 0.14) : NSColor(white: 0.0, alpha: 0.10)

        let chips = metrics.compactMap { buildChip(for: $0, snapshot: snapshot, settings: settings, fgPrimary: fgPrimary) }
        var contentW: CGFloat = emblemW + alertSpace + 7.5
        var widths: [CGFloat] = []

        for (i, chip) in chips.enumerated() {
            let w = measureChip(chip, compact: compact, includeSpark: showSpark && chip.label == "CPU", sparkW: sparkW, fgPrimary: fgPrimary, fgSecondary: fgSecondary)
            widths.append(w)
            contentW += w + (i > 0 ? chipGap : 0)
        }

        let totalW = max(40, ceil(contentW + padX * 2 + 1.0))
        let image = NSImage(size: NSSize(width: totalW, height: height), flipped: false) { rect in
            let pillRect = NSRect(x: 0.5, y: 1.5, width: rect.width - 1.0, height: rect.height - 3.0)
            let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 6.5, yRadius: 6.5)
            pillFill.setFill()
            pillPath.fill()
            pillBorder.setStroke()
            pillPath.lineWidth = 0.75
            pillPath.stroke()

            var x = padX
            drawEmblem(atX: x, height: rect.height, colorize: settings.colorizeMenuBar, fg: fgPrimary)
            x += emblemW

            if activeAlerts > 0 {
                x += 2.5
                NSColor(calibratedRed: 1.0, green: 0.34, blue: 0.30, alpha: 1.0).setFill()
                NSBezierPath(ovalIn: NSRect(x: x, y: rect.height / 2 - 2.2, width: 4.4, height: 4.4)).fill()
                x += 4.5
            }

            x += 3.5
            drawDivider(atX: x, yMin: 5.5, yMax: rect.height - 5.5, color: dividerColor)
            x += 4.5

            for (i, chip) in chips.enumerated() {
                if i > 0 {
                    x += chipGap * 0.45
                    drawDivider(atX: x, yMin: 7.0, yMax: rect.height - 7.0, color: dividerColor)
                    x += chipGap * 0.55
                }
                drawChip(
                    chip,
                    atX: x,
                    height: rect.height,
                    compact: compact,
                    includeSpark: showSpark && chip.label == "CPU",
                    sparkW: sparkW,
                    history: cpuHistory,
                    fgPrimary: fgPrimary,
                    fgSecondary: fgSecondary
                )
                x += widths[i]
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    public static func renderIndividualItem(
        metric: MenuBarMetric,
        snapshot: TelemetrySnapshot,
        history: [Double],
        settings: SettingsStore,
        isDarkMenuBar: Bool
    ) -> NSImage {
        let height: CGFloat = 22.0
        let fgPrimary = isDarkMenuBar ? NSColor(white: 0.96, alpha: 0.96) : NSColor(white: 0.08, alpha: 0.95)
        let fgSecondary = isDarkMenuBar ? NSColor(white: 0.80, alpha: 0.70) : NSColor(white: 0.28, alpha: 0.72)

        guard let chip = buildChip(for: metric, snapshot: snapshot, settings: settings, fgPrimary: fgPrimary) else {
            return NSImage(size: NSSize(width: 18, height: height))
        }

        let compact = settings.compactMenuBar
        let includeSpark = settings.showSparklinesInMenuBar && history.count >= 2 && (metric == .cpu || metric == .memory || metric == .gpu)
        let sparkW: CGFloat = includeSpark ? 18.0 : 0.0
        let w = measureChip(chip, compact: compact, includeSpark: includeSpark, sparkW: sparkW, fgPrimary: fgPrimary, fgSecondary: fgSecondary)

        let image = NSImage(size: NSSize(width: ceil(w + 8.0), height: height), flipped: false) { rect in
            drawChip(
                chip,
                atX: 4.0,
                height: rect.height,
                compact: compact,
                includeSpark: includeSpark,
                sparkW: sparkW,
                history: history,
                fgPrimary: fgPrimary,
                fgSecondary: fgSecondary
            )
            return true
        }
        image.isTemplate = false
        return image
    }

    // Crisp 4-bar in4 emblem matching the AppIcon motif
    private static func drawEmblem(atX x: CGFloat, height: CGFloat, colorize: Bool, fg: NSColor) {
        let colors: [NSColor] = colorize ? [
            NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 1.0),
            NSColor(calibratedRed: 0.55, green: 0.49, blue: 1.00, alpha: 1.0),
            NSColor(calibratedRed: 0.20, green: 0.84, blue: 0.62, alpha: 1.0),
            NSColor(calibratedRed: 0.99, green: 0.72, blue: 0.24, alpha: 1.0)
        ] : [fg, fg, fg, fg]

        let heights: [CGFloat] = [4.5, 8.0, 6.0, 10.0]
        let barW: CGFloat = 1.8
        let gap: CGFloat = 1.2
        let baseY: CGFloat = (height - 10.0) / 2.0

        for i in 0..<4 {
            let bx = x + CGFloat(i) * (barW + gap)
            let rect = NSRect(x: bx, y: baseY, width: barW, height: heights[i])
            colors[i].setFill()
            NSBezierPath(roundedRect: rect, xRadius: 0.9, yRadius: 0.9).fill()
        }
    }

    private static func drawDivider(atX x: CGFloat, yMin: CGFloat, yMax: CGFloat, color: NSColor) {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: x, y: yMin))
        p.line(to: NSPoint(x: x, y: yMax))
        color.setStroke()
        p.lineWidth = 0.7
        p.stroke()
    }

    private static func buildChip(
        for metric: MenuBarMetric,
        snapshot: TelemetrySnapshot,
        settings: SettingsStore,
        fgPrimary: NSColor
    ) -> MetricChip? {
        let useColor = settings.colorizeMenuBar
        switch metric {
        case .cpu:
            let pct = snapshot.cpu.totalUsage
            let color: NSColor = !useColor ? fgPrimary
                : pct >= 85 ? NSColor(calibratedRed: 1.0, green: 0.35, blue: 0.32, alpha: 1.0)
                : pct >= 60 ? NSColor(calibratedRed: 1.0, green: 0.70, blue: 0.20, alpha: 1.0)
                : NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 1.0)
            let txt = TelemetryFormat.percent(pct)
            return MetricChip(dotColor: color, label: "CPU", compactValue: txt, value: txt, secondaryValue: nil, minCompactWidth: 25, minStackedWidth: 26)

        case .memory:
            let pct = snapshot.memory.usedPercent
            let color: NSColor = !useColor ? fgPrimary
                : (snapshot.memory.pressure == .critical || pct >= 90) ? NSColor(calibratedRed: 1.0, green: 0.35, blue: 0.32, alpha: 1.0)
                : (snapshot.memory.pressure == .warning || pct >= 78) ? NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.22, alpha: 1.0)
                : NSColor(calibratedRed: 0.55, green: 0.49, blue: 1.0, alpha: 1.0)
            let txt = TelemetryFormat.percent(pct)
            return MetricChip(dotColor: color, label: "RAM", compactValue: txt, value: txt, secondaryValue: nil, minCompactWidth: 25, minStackedWidth: 26)

        case .network:
            let down = "↓" + TelemetryFormat.compactSpeed(bytesPerSec: snapshot.network.downloadBytesPerSec, useBits: settings.useNetworkBits)
            let up = "↑" + TelemetryFormat.compactSpeed(bytesPerSec: snapshot.network.uploadBytesPerSec, useBits: settings.useNetworkBits)
            let dom = snapshot.network.uploadBytesPerSec > snapshot.network.downloadBytesPerSec * 1.5 ? up : down
            let color = useColor ? NSColor(calibratedRed: 0.20, green: 0.84, blue: 0.62, alpha: 1.0) : fgPrimary
            return MetricChip(dotColor: color, label: "NET", compactValue: dom, value: down, secondaryValue: up, minCompactWidth: 34, minStackedWidth: 36)

        case .battery:
            guard snapshot.battery.isPresent else { return nil }
            let pct = snapshot.battery.chargePercent
            let color: NSColor = !useColor ? fgPrimary
                : snapshot.battery.isCharging ? NSColor(calibratedRed: 0.25, green: 0.86, blue: 0.56, alpha: 1.0)
                : pct <= 15 ? NSColor(calibratedRed: 1.0, green: 0.36, blue: 0.32, alpha: 1.0)
                : pct <= 30 ? NSColor(calibratedRed: 1.0, green: 0.74, blue: 0.22, alpha: 1.0)
                : NSColor(calibratedRed: 0.35, green: 0.86, blue: 0.54, alpha: 1.0)
            let txt = "\(Int(pct.rounded()))%\(snapshot.battery.isCharging ? "⚡" : "")"
            return MetricChip(dotColor: color, label: "BAT", compactValue: txt, value: txt, secondaryValue: nil, minCompactWidth: 28, minStackedWidth: 28)

        case .disk:
            let io = snapshot.disk.readBytesPerSec + snapshot.disk.writeBytesPerSec
            let txt = io >= 50_000
                ? TelemetryFormat.compactSpeed(bytesPerSec: io, useBits: false)
                : (snapshot.disk.volumes.first(where: { $0.mountPoint == "/" }).map { "\(Int($0.usedPercent.rounded()))%" } ?? "—")
            let color = useColor ? NSColor(calibratedRed: 0.99, green: 0.60, blue: 0.24, alpha: 1.0) : fgPrimary
            return MetricChip(dotColor: color, label: "DSK", compactValue: txt, value: txt, secondaryValue: nil, minCompactWidth: 26, minStackedWidth: 26)

        case .gpu:
            let txt: String
            if let util = snapshot.gpu.deviceUtilization {
                txt = TelemetryFormat.percent(util)
            } else if let temp = snapshot.gpu.peakTempC {
                txt = "\(Int(temp.rounded()))°"
            } else {
                txt = String(snapshot.gpu.thermalLevel.label.prefix(4)).uppercased()
            }
            let color = useColor ? NSColor(calibratedRed: 0.98, green: 0.46, blue: 0.62, alpha: 1.0) : fgPrimary
            return MetricChip(dotColor: color, label: "GPU", compactValue: txt, value: txt, secondaryValue: nil, minCompactWidth: 26, minStackedWidth: 26)
        }
    }

    private static func measureChip(
        _ chip: MetricChip,
        compact: Bool,
        includeSpark: Bool,
        sparkW: CGFloat,
        fgPrimary: NSColor,
        fgSecondary: NSColor
    ) -> CGFloat {
        let dotSpace: CGFloat = 6.5
        let sparkPart = includeSpark ? (sparkW + 3.0) : 0.0

        if compact {
            let valW = (chip.compactValue as NSString).size(withAttributes: [.font: compactFont, .foregroundColor: fgPrimary]).width
            return dotSpace + max(chip.minCompactWidth, valW) + sparkPart
        }

        if let secondary = chip.secondaryValue {
            let attrs: [NSAttributedString.Key: Any] = [.font: netStackFont, .foregroundColor: fgPrimary]
            let w1 = (chip.value as NSString).size(withAttributes: attrs).width
            let w2 = (secondary as NSString).size(withAttributes: attrs).width
            return dotSpace + max(chip.minStackedWidth, max(w1, w2))
        }

        let lw = (chip.label as NSString).size(withAttributes: [.font: labelFont, .foregroundColor: fgSecondary]).width
        let vw = (chip.value as NSString).size(withAttributes: [.font: stackedValFont, .foregroundColor: fgPrimary]).width
        return dotSpace + max(chip.minStackedWidth, max(lw, vw)) + sparkPart
    }

    private static func drawChip(
        _ chip: MetricChip,
        atX startX: CGFloat,
        height: CGFloat,
        compact: Bool,
        includeSpark: Bool,
        sparkW: CGFloat,
        history: [Double],
        fgPrimary: NSColor,
        fgSecondary: NSColor
    ) {
        var x = startX
        chip.dotColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: x, y: height / 2.0 - 2.0, width: 4.0, height: 4.0)).fill()
        x += 6.5

        if compact {
            let attrs: [NSAttributedString.Key: Any] = [.font: compactFont, .foregroundColor: fgPrimary]
            let str = chip.compactValue as NSString
            let size = str.size(withAttributes: attrs)
            str.draw(at: NSPoint(x: x, y: (height - size.height) / 2.0 + 0.3), withAttributes: attrs)
            x += max(chip.minCompactWidth, size.width)
        } else if let secondary = chip.secondaryValue {
            let topAttrs: [NSAttributedString.Key: Any] = [.font: netStackFont, .foregroundColor: fgPrimary]
            let botAttrs: [NSAttributedString.Key: Any] = [.font: netStackFont, .foregroundColor: fgSecondary]
            (chip.value as NSString).draw(at: NSPoint(x: x, y: 10.7), withAttributes: topAttrs)
            (secondary as NSString).draw(at: NSPoint(x: x, y: 1.8), withAttributes: botAttrs)
            return
        } else {
            let labelAttrs: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: fgSecondary]
            let valAttrs: [NSAttributedString.Key: Any] = [.font: stackedValFont, .foregroundColor: fgPrimary]
            let lStr = chip.label as NSString
            let vStr = chip.value as NSString
            let w = max(chip.minStackedWidth, max(lStr.size(withAttributes: labelAttrs).width, vStr.size(withAttributes: valAttrs).width))
            lStr.draw(at: NSPoint(x: x, y: 11.6), withAttributes: labelAttrs)
            vStr.draw(at: NSPoint(x: x, y: 1.5), withAttributes: valAttrs)
            x += w
        }

        if includeSpark && history.count >= 2 {
            x += 3.0
            let sparkRect = NSRect(x: x, y: 5.5, width: sparkW, height: 11.0)
            let slice = Array(history.suffix(16))
            let maxVal = max(25.0, slice.max() ?? 100.0)
            let path = NSBezierPath()
            for (idx, val) in slice.enumerated() {
                let px = sparkRect.minX + sparkRect.width * CGFloat(idx) / CGFloat(max(1, slice.count - 1))
                let py = sparkRect.minY + CGFloat(max(0, min(1, val / maxVal))) * sparkRect.height
                if idx == 0 { path.move(to: NSPoint(x: px, y: py)) } else { path.line(to: NSPoint(x: px, y: py)) }
            }
            chip.dotColor.withAlphaComponent(0.95).setStroke()
            path.lineWidth = 1.25
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }
    }
}
