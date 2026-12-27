import AppKit
import SwiftUI

private final class MicroHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
public final class FloatingHUDController {
    private let panel: MicroHUDPanel
    private let posKey = "in4.hudOrigin"
    private var moveObserver: Any?

    public init(
        engine: TelemetryEngine,
        settings: SettingsStore,
        onOpenTab: @escaping (DashboardTab) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        let view = FloatingHUDView(engine: engine, settings: settings, onOpenTab: onOpenTab, onDismiss: onDismiss)
        let hosting = NSHostingView(rootView: view)
        let size = NSSize(width: 396, height: 42)

        let p = MicroHUDPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.contentView = hosting
        self.panel = p

        restorePosition()
        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: p,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.savePosition() }
        }
    }

    deinit {
        if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
    }

    public func setVisible(_ visible: Bool) {
        if visible {
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
    }

    private func restorePosition() {
        if let saved = UserDefaults.standard.string(forKey: posKey) {
            let pt = NSPointFromString(saved)
            if NSScreen.screens.contains(where: { $0.visibleFrame.contains(pt) }) {
                panel.setFrameOrigin(pt)
                return
            }
        }
        if let screen = NSScreen.main {
            let v = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: v.maxX - panel.frame.width - 18, y: v.minY + 18))
        }
    }

    private func savePosition() {
        UserDefaults.standard.set(NSStringFromPoint(panel.frame.origin), forKey: posKey)
    }
}

private struct FloatingHUDView: View {
    @ObservedObject var engine: TelemetryEngine
    @ObservedObject var settings: SettingsStore
    let onOpenTab: (DashboardTab) -> Void
    let onDismiss: () -> Void

    var body: some View {
        let s = engine.snapshot
        ZStack {
            VibrancyBackground(material: .hudWindow, blendingMode: .behindWindow)

            HStack(spacing: 10) {
                In4Mark(size: 13)

                hudItem(color: In4Palette.forUsage(s.cpu.totalUsage, base: In4Palette.cpu), label: "CPU", value: TelemetryFormat.percent(s.cpu.totalUsage)) {
                    onOpenTab(.cpu)
                }

                SparklineView(values: Array(engine.cpuHistory.values.suffix(24)), color: In4Palette.cpu, maxValue: 100, lineWidth: 1.4, fillOpacity: 0.18)
                    .frame(width: 34, height: 18)

                hudDivider

                hudItem(color: In4Palette.memory, label: "RAM", value: TelemetryFormat.percent(s.memory.usedPercent)) {
                    onOpenTab(.memory)
                }

                hudDivider

                hudItem(
                    color: In4Palette.gpu,
                    label: s.gpu.peakTempC != nil ? "TEMP" : "GPU",
                    value: s.gpu.peakTempC.map { "\(Int($0.rounded()))°C" } ?? (s.gpu.deviceUtilization.map { TelemetryFormat.percent($0) } ?? s.gpu.thermalLevel.label)
                ) {
                    onOpenTab(.gpu)
                }

                hudDivider

                hudItem(
                    color: In4Palette.netDown,
                    label: "NET",
                    value: "↓" + TelemetryFormat.compactSpeed(bytesPerSec: s.network.downloadBytesPerSec, useBits: settings.useNetworkBits)
                ) {
                    onOpenTab(.network)
                }

                Spacer(minLength: 2)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("Hide Mini HUD")
            }
            .padding(.horizontal, 11)
        }
        .frame(width: 396, height: 42)
        .clipShape(Capsule())
        .overlay(
            Capsule().strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.9)
        )
    }

    private var hudDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.12))
            .frame(width: 0.75, height: 18)
    }

    private func hudItem(color: Color, label: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Circle().fill(color).frame(width: 4.5, height: 4.5)
                    Text(label)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                Text(value)
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .buttonStyle(.plain)
    }
}
