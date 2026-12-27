import AppKit
import SwiftUI

// MARK: - Palette

public enum In4Palette {
    public static let cpu = Color(red: 0.22, green: 0.74, blue: 0.97)
    public static let memory = Color(red: 0.56, green: 0.50, blue: 1.00)
    public static let netDown = Color(red: 0.20, green: 0.85, blue: 0.62)
    public static let netUp = Color(red: 0.99, green: 0.72, blue: 0.24)
    public static let disk = Color(red: 0.99, green: 0.58, blue: 0.24)
    public static let battery = Color(red: 0.28, green: 0.86, blue: 0.54)
    public static let gpu = Color(red: 0.98, green: 0.46, blue: 0.62)
    public static let warning = Color(red: 0.99, green: 0.73, blue: 0.20)
    public static let critical = Color(red: 1.00, green: 0.36, blue: 0.34)

    public static func forTab(_ tab: DashboardTab) -> Color {
        switch tab {
        case .overview: return cpu
        case .cpu: return cpu
        case .memory: return memory
        case .network: return netDown
        case .disk: return disk
        case .battery: return battery
        case .gpu: return gpu
        case .alerts: return warning
        }
    }

    public static func forUsage(_ pct: Double, base: Color) -> Color {
        pct >= 90 ? critical : (pct >= 76 ? warning : base)
    }

    public static func forHealth(_ score: Int) -> Color {
        score >= 80 ? battery : (score >= 55 ? warning : critical)
    }

    public static func forThermal(_ level: ThermalLevel) -> Color {
        switch level {
        case .nominal: return battery
        case .fair: return warning
        case .serious: return .orange
        case .critical: return critical
        }
    }

    public static func forPressure(_ level: MemoryPressureLevel) -> Color {
        switch level {
        case .nominal: return battery
        case .warning: return warning
        case .critical: return critical
        }
    }
}

// MARK: - Brand Mark & Vibrancy

public struct In4Mark: View {
    public var size: CGFloat = 16

    public init(size: CGFloat = 16) { self.size = size }

    public var body: some View {
        let colors: [Color] = [In4Palette.cpu, In4Palette.memory, In4Palette.netDown, In4Palette.netUp]
        let heights: [CGFloat] = [0.46, 0.78, 0.60, 1.0]
        HStack(alignment: .bottom, spacing: max(1.5, size * 0.11)) {
            ForEach(0..<4, id: \.self) { i in
                Capsule()
                    .fill(colors[i])
                    .frame(width: max(2, size * 0.17), height: size * heights[i])
            }
        }
        .frame(height: size)
    }
}

public struct VibrancyBackground: NSViewRepresentable {
    public var material: NSVisualEffectView.Material
    public var blendingMode: NSVisualEffectView.BlendingMode

    public init(material: NSVisualEffectView.Material = .popover, blendingMode: NSVisualEffectView.BlendingMode = .behindWindow) {
        self.material = material
        self.blendingMode = blendingMode
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blendingMode
        v.state = .active
        v.wantsLayer = true
        return v
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

// MARK: - Liquid Glass Card

public struct GlassCard<Content: View>: View {
    public var padding: CGFloat
    public var cornerRadius: CGFloat
    public var accentGlow: Color?
    @ViewBuilder public var content: () -> Content

    public init(
        padding: CGFloat = 12,
        cornerRadius: CGFloat = 13,
        accentGlow: Color? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.accentGlow = accentGlow
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                    if let glow = accentGlow {
                        RadialGradient(
                            colors: [glow.opacity(0.11), .clear],
                            center: .topLeading,
                            startRadius: 4,
                            endRadius: 210
                        )
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    }
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.18), Color.primary.opacity(0.07)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.75
                        )
                }
            )
    }
}

// MARK: - Smooth Curves & Hover-Scrubbable Charts

private func smoothPath(points: [CGPoint]) -> Path {
    var path = Path()
    guard let first = points.first else { return path }
    path.move(to: first)
    if points.count == 2 {
        path.addLine(to: points[1])
        return path
    }
    for i in 1..<points.count {
        let prev = points[i - 1]
        let cur = points[i]
        let mid = CGPoint(x: (prev.x + cur.x) * 0.5, y: (prev.y + cur.y) * 0.5)
        path.addQuadCurve(to: mid, control: prev)
        if i == points.count - 1 {
            path.addLine(to: cur)
        }
    }
    return path
}

public struct SparklineView: View {
    public let values: [Double]
    public let color: Color
    public var maxValue: Double? = nil
    public var lineWidth: CGFloat = 1.6
    public var fillOpacity: Double = 0.22

    public init(values: [Double], color: Color, maxValue: Double? = nil, lineWidth: CGFloat = 1.6, fillOpacity: Double = 0.22) {
        self.values = values
        self.color = color
        self.maxValue = maxValue
        self.lineWidth = lineWidth
        self.fillOpacity = fillOpacity
    }

    public var body: some View {
        Canvas { ctx, size in
            guard values.count >= 2, size.width > 2, size.height > 2 else {
                var base = Path()
                base.move(to: CGPoint(x: 0, y: size.height - 2))
                base.addLine(to: CGPoint(x: size.width, y: size.height - 2))
                ctx.stroke(base, with: .color(color.opacity(0.25)), lineWidth: 1)
                return
            }

            let top = max(1e-6, maxValue ?? max(1.0, (values.max() ?? 1.0) * 1.12))
            let stepX = size.width / CGFloat(values.count - 1)
            let padTop: CGFloat = 2.0
            let usableH = max(1.0, size.height - padTop - 1.5)

            let pts: [CGPoint] = values.enumerated().map { idx, val in
                let norm = max(0, min(1, val / top))
                return CGPoint(x: CGFloat(idx) * stepX, y: padTop + (1 - CGFloat(norm)) * usableH)
            }

            let line = smoothPath(points: pts)
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()

            ctx.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(fillOpacity), color.opacity(0.0)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
    }
}

private final class ChartHoverState: ObservableObject {
    @Published var hoverX: CGFloat? = nil
}

public struct InteractiveChartView: View {
    public let values: [Double]
    public let color: Color
    public var maxValue: Double? = nil
    public var sampleInterval: Double = 1.0
    public var formatValue: (Double) -> String

    @StateObject private var hover = ChartHoverState()

    public init(
        values: [Double],
        color: Color,
        maxValue: Double? = nil,
        sampleInterval: Double = 1.0,
        formatValue: @escaping (Double) -> String
    ) {
        self.values = values
        self.color = color
        self.maxValue = maxValue
        self.sampleInterval = sampleInterval
        self.formatValue = formatValue
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let top = max(1e-6, maxValue ?? max(1.0, (values.max() ?? 1.0) * 1.15))

            ZStack(alignment: .topLeading) {
                // Subtle horizontal reference grid
                VStack {
                    Divider().opacity(0.18)
                    Spacer()
                    Divider().opacity(0.14)
                    Spacer()
                    Divider().opacity(0.18)
                }

                SparklineView(values: values, color: color, maxValue: top, lineWidth: 1.9, fillOpacity: 0.26)

                // Hover crosshair + live scrub badge
                if let hx = hover.hoverX, values.count >= 2, w > 4 {
                    let frac = max(0, min(1, hx / w))
                    let idx = min(values.count - 1, max(0, Int((frac * CGFloat(values.count - 1)).rounded())))
                    let px = CGFloat(idx) / CGFloat(values.count - 1) * w
                    let val = values[idx]
                    let norm = max(0, min(1, val / top))
                    let py = 2.0 + (1 - CGFloat(norm)) * max(1, h - 3.5)
                    let secsAgo = Int((Double(values.count - 1 - idx) * sampleInterval).rounded())

                    Path { p in
                        p.move(to: CGPoint(x: px, y: 0))
                        p.addLine(to: CGPoint(x: px, y: h))
                    }
                    .stroke(Color.primary.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))

                    Circle()
                        .fill(color)
                        .frame(width: 7, height: 7)
                        .overlay(Circle().stroke(.white, lineWidth: 1.5))
                        .position(x: px, y: py)

                    Text("\(formatValue(val)) · \(secsAgo == 0 ? "now" : "\(secsAgo)s ago")")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(color.opacity(0.45), lineWidth: 0.75))
                        .position(x: min(max(58, px), w - 58), y: 11)
                } else if let peak = values.max(), values.count >= 3 {
                    let avg = values.reduce(0, +) / Double(values.count)
                    HStack(spacing: 6) {
                        Text("Peak \(formatValue(peak))")
                        Text("·")
                        Text("Avg \(formatValue(avg))")
                    }
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
                    .padding(.leading, 2)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc): hover.hoverX = loc.x
                case .ended: hover.hoverX = nil
                }
            }
        }
    }
}

public struct DualInteractiveChartView: View {
    public let primary: [Double]
    public let secondary: [Double]
    public let primaryColor: Color
    public let secondaryColor: Color
    public let primaryPrefix: String
    public let secondaryPrefix: String
    public var sampleInterval: Double = 1.0
    public let formatValue: (Double) -> String

    @StateObject private var hover = ChartHoverState()

    public init(
        primary: [Double],
        secondary: [Double],
        primaryColor: Color,
        secondaryColor: Color,
        primaryPrefix: String,
        secondaryPrefix: String,
        sampleInterval: Double = 1.0,
        formatValue: @escaping (Double) -> String
    ) {
        self.primary = primary
        self.secondary = secondary
        self.primaryColor = primaryColor
        self.secondaryColor = secondaryColor
        self.primaryPrefix = primaryPrefix
        self.secondaryPrefix = secondaryPrefix
        self.sampleInterval = sampleInterval
        self.formatValue = formatValue
    }

    public var body: some View {
        let peak = max(1024.0, max(primary.max() ?? 0, secondary.max() ?? 0)) * 1.15

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack(alignment: .topLeading) {
                VStack {
                    Divider().opacity(0.18)
                    Spacer()
                    Divider().opacity(0.14)
                    Spacer()
                    Divider().opacity(0.18)
                }

                SparklineView(values: secondary, color: secondaryColor, maxValue: peak, lineWidth: 1.5, fillOpacity: 0.14)
                SparklineView(values: primary, color: primaryColor, maxValue: peak, lineWidth: 1.8, fillOpacity: 0.22)

                if let hx = hover.hoverX, primary.count >= 2, w > 4 {
                    let frac = max(0, min(1, hx / w))
                    let idx = min(primary.count - 1, max(0, Int((frac * CGFloat(primary.count - 1)).rounded())))
                    let px = CGFloat(idx) / CGFloat(primary.count - 1) * w
                    let v1 = primary[idx]
                    let v2 = idx < secondary.count ? secondary[idx] : 0
                    let secsAgo = Int((Double(primary.count - 1 - idx) * sampleInterval).rounded())

                    Path { p in
                        p.move(to: CGPoint(x: px, y: 0))
                        p.addLine(to: CGPoint(x: px, y: h))
                    }
                    .stroke(Color.primary.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))

                    Text("\(primaryPrefix)\(formatValue(v1))  \(secondaryPrefix)\(formatValue(v2)) · \(secsAgo == 0 ? "now" : "\(secsAgo)s")")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(primaryColor.opacity(0.4), lineWidth: 0.75))
                        .position(x: min(max(92, px), w - 92), y: 11)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc): hover.hoverX = loc.x
                case .ended: hover.hoverX = nil
                }
            }
        }
    }
}

// MARK: - Gauges, Bars & Shared Micro-Components

public struct RingGaugeView: View {
    public let progress: Double
    public let color: Color
    public var lineWidth: CGFloat = 6.5
    public var size: CGFloat = 72.0
    public var centerText: String
    public var subtitle: String? = nil

    public var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.085), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(1, progress))))
                .stroke(
                    AngularGradient(colors: [color.opacity(0.75), color], center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.35), value: progress)

            VStack(spacing: 0) {
                Text(centerText)
                    .font(.system(size: size * 0.25, weight: .bold, design: .rounded))
                    .monospacedDigit()
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: max(7.5, size * 0.115), weight: .bold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
    }
}

public struct MetricBar: View {
    public let progress: Double // 0...1
    public let color: Color
    public var height: CGFloat = 6

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(color)
                    .frame(width: max(3, geo.size.width * CGFloat(max(0, min(1, progress)))))
                    .animation(.easeOut(duration: 0.25), value: progress)
            }
        }
        .frame(height: height)
    }
}

public struct StatBlock: View {
    public let label: String
    public let value: String
    public var color: Color = .primary

    public init(_ label: String, _ value: String, color: Color = .primary) {
        self.label = label
        self.value = value
        self.color = color
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

public struct StatusPill: View {
    public let text: String
    public let color: Color

    public init(_ text: String, color: Color) {
        self.text = text
        self.color = color
    }

    public var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5.5, height: 5.5)
            Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.14)))
    }
}

public struct KeyValueRow: View {
    public let label: String
    public let value: String
    public var valueColor: Color? = nil

    public init(_ label: String, _ value: String, valueColor: Color? = nil) {
        self.label = label
        self.value = value
        self.valueColor = valueColor
    }

    public var body: some View {
        HStack {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(valueColor ?? .primary)
        }
    }
}

// MARK: - Rich Process Inspector Row + Searchable List

private final class ProcessRowState: ObservableObject {
    @Published var isHovering = false
    @Published var killStage: Int = 0 // 0=idle, 1=confirm quit, 2=confirm force kill
}

public struct ProcessRowView: View {
    public let process: ProcessSnapshot
    public let emphasizeMemory: Bool
    public let barFraction: Double
    public let onKilled: () -> Void

    @StateObject private var rowState = ProcessRowState()

    public init(process: ProcessSnapshot, emphasizeMemory: Bool = false, barFraction: Double = 0, onKilled: @escaping () -> Void = {}) {
        self.process = process
        self.emphasizeMemory = emphasizeMemory
        self.barFraction = barFraction
        self.onKilled = onKilled
    }

    public var body: some View {
        let protected = ProcessActions.isProtected(pid: process.pid, name: process.name)
        let accent = emphasizeMemory ? In4Palette.memory : (process.cpuPercent >= 50 ? In4Palette.warning : In4Palette.cpu)

        ZStack(alignment: .leading) {
            if barFraction > 0.02 {
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(accent.opacity(0.08))
                        .frame(width: max(4, geo.size.width * CGFloat(min(1, barFraction))))
                }
            }

            HStack(spacing: 7) {
                Image(nsImage: ProcessActions.appIcon(for: process.pid, path: process.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                VStack(alignment: .leading, spacing: 0.5) {
                    Text(process.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                    Text("PID \(process.pid) · \(process.threadCount) thr")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }

                Spacer(minLength: 4)

                if rowState.isHovering {
                    HStack(spacing: 4) {
                        if let path = process.path, !path.isEmpty {
                            Button { ProcessActions.revealInFinder(path: path) } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Reveal in Finder")
                        }

                        if !protected {
                            Button {
                                if rowState.killStage == 1 {
                                    ProcessActions.terminate(pid: process.pid, name: process.name, force: false)
                                    rowState.killStage = 0
                                    onKilled()
                                } else {
                                    rowState.killStage = 1
                                }
                            } label: {
                                Text(rowState.killStage == 1 ? "Confirm" : "Quit")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(rowState.killStage == 1 ? .white : In4Palette.warning)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(rowState.killStage == 1 ? In4Palette.warning : In4Palette.warning.opacity(0.16)))
                            }
                            .buttonStyle(.plain)
                            .help("Graceful Quit (SIGTERM)")

                            Button {
                                if rowState.killStage == 2 {
                                    ProcessActions.terminate(pid: process.pid, name: process.name, force: true)
                                    rowState.killStage = 0
                                    onKilled()
                                } else {
                                    rowState.killStage = 2
                                }
                            } label: {
                                Text(rowState.killStage == 2 ? "Kill!" : "Force")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(rowState.killStage == 2 ? .white : In4Palette.critical)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(rowState.killStage == 2 ? In4Palette.critical : In4Palette.critical.opacity(0.14)))
                            }
                            .buttonStyle(.plain)
                            .help("Force Quit (SIGKILL)")
                        }
                    }
                }

                if emphasizeMemory {
                    Text(TelemetryFormat.bytes(process.memoryBytes))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(In4Palette.memory)
                        .frame(width: 60, alignment: .trailing)
                    Text(String(format: "%.1f%%", process.cpuPercent))
                        .font(.system(size: 9.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 38, alignment: .trailing)
                } else {
                    Text(String(format: "%.1f%%", process.cpuPercent))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(accent)
                        .frame(width: 46, alignment: .trailing)
                    Text(TelemetryFormat.bytes(process.memoryBytes))
                        .font(.system(size: 9.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
        }
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(rowState.isHovering ? Color.primary.opacity(0.065) : .clear)
        )
        .onHover { hovering in
            rowState.isHovering = hovering
            if !hovering { rowState.killStage = 0 }
        }
    }
}

private final class SearchFieldState: ObservableObject {
    @Published var query = ""
}

public struct ProcessSearchCard: View {
    public let title: String
    public let processes: [ProcessSnapshot]
    public let emphasizeMemory: Bool
    public let maxCount: Int
    public let onKilled: () -> Void

    @StateObject private var search = SearchFieldState()

    public init(
        title: String,
        processes: [ProcessSnapshot],
        emphasizeMemory: Bool,
        maxCount: Int = 10,
        onKilled: @escaping () -> Void
    ) {
        self.title = title
        self.processes = processes
        self.emphasizeMemory = emphasizeMemory
        self.maxCount = maxCount
        self.onKilled = onKilled
    }

    public var body: some View {
        let trimmed = search.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = trimmed.isEmpty
            ? Array(processes.prefix(maxCount))
            : processes.filter { $0.name.lowercased().contains(trimmed) || String($0.pid).contains(trimmed) }
        let maxMetric: Double = emphasizeMemory
            ? max(1, Double(processes.first?.memoryBytes ?? 1))
            : max(20, processes.first?.cpuPercent ?? 100)

        GlassCard(padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                        TextField("Filter…", text: $search.query)
                            .textFieldStyle(.plain)
                            .font(.system(size: 10.5))
                            .frame(width: 96)
                        if !search.query.isEmpty {
                            Button { search.query = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
                }

                if filtered.isEmpty {
                    Text(trimmed.isEmpty ? "Sampling processes…" : "No processes match \"\(search.query)\"")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .padding(.vertical, 8)
                } else {
                    ForEach(filtered) { proc in
                        let frac = emphasizeMemory
                            ? Double(proc.memoryBytes) / maxMetric
                            : proc.cpuPercent / maxMetric
                        ProcessRowView(process: proc, emphasizeMemory: emphasizeMemory, barFraction: frac, onKilled: onKilled)
                    }
                }
            }
        }
    }
}
