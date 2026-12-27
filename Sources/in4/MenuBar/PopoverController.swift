import AppKit
import SwiftUI

private final class FloatingDashboardPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

@MainActor
public final class PopoverController {
    private let panel: FloatingDashboardPanel
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var onVisibilityChanged: ((Bool) -> Void)?
    public var statusBarButtonFramesProvider: (() -> [NSRect])?
    public var onKeyShortcut: ((NSEvent) -> Bool)?

    public let panelSize = NSSize(width: 472, height: 616)

    public init(rootView: some View, onVisibilityChanged: ((Bool) -> Void)? = nil) {
        self.onVisibilityChanged = onVisibilityChanged

        let panel = FloatingDashboardPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = NSHostingView(rootView: rootView)

        self.panel = panel
        self.panel.onEscape = { [weak self] in self?.close() }
    }

    public var isVisible: Bool { panel.isVisible }

    public func toggle(relativeTo button: NSStatusBarButton?) {
        isVisible ? close() : show(relativeTo: button)
    }

    public func show(relativeTo button: NSStatusBarButton?) {
        positionPanel(relativeTo: button)
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.13
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        installMonitors()
        onVisibilityChanged?(true)
    }

    public func close() {
        guard panel.isVisible else { return }
        removeMonitors()
        panel.orderOut(nil)
        onVisibilityChanged?(false)
    }

    private func positionPanel(relativeTo button: NSStatusBarButton?) {
        guard let screen = button?.window?.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame

        var originX = visible.maxX - panelSize.width - 12
        var originY = visible.maxY - panelSize.height - 6

        if let button, let win = button.window {
            let btnScreen = win.convertToScreen(button.convert(button.bounds, to: nil))
            originX = btnScreen.midX - panelSize.width / 2.0
            originY = btnScreen.minY - panelSize.height - 6.0
        }

        originX = max(visible.minX + 8, min(originX, visible.maxX - panelSize.width - 8))
        originY = max(visible.minY + 8, min(originY, visible.maxY - panelSize.height - 4))
        panel.setFrame(NSRect(x: round(originX), y: round(originY), width: panelSize.width, height: panelSize.height), display: true)
    }

    private func installMonitors() {
        removeMonitors()

        // Avoid double-toggling when clicking our own status item buttons
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !SettingsStore.shared.popoverPinned else { return }
                let mouseLoc = NSEvent.mouseLocation
                if let frames = self.statusBarButtonFramesProvider?(),
                   frames.contains(where: { $0.insetBy(dx: -4, dy: -4).contains(mouseLoc) }) {
                    return
                }
                self.close()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { // Esc
                self.close()
                return nil
            }
            if let handler = self.onKeyShortcut, handler(event) {
                return nil
            }
            return event
        }
    }

    private func removeMonitors() {
        if let g = globalMouseMonitor { NSEvent.removeMonitor(g); globalMouseMonitor = nil }
        if let l = localKeyMonitor { NSEvent.removeMonitor(l); localKeyMonitor = nil }
    }
}
