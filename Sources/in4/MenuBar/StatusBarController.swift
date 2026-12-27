import AppKit
import Combine
import SwiftUI

@MainActor
public final class StatusBarController: NSObject {
    private let engine: TelemetryEngine
    private let settings: SettingsStore
    private let onSelectTab: (DashboardTab) -> Void
    private let onOpenSettings: () -> Void
    private let popover: PopoverController

    private var unifiedItem: NSStatusItem?
    private var individualItems: [MenuBarMetric: NSStatusItem] = [:]
    private var cancellables = Set<AnyCancellable>()
    private weak var lastAnchorButton: NSStatusBarButton?

    public init(
        engine: TelemetryEngine,
        settings: SettingsStore,
        popover: PopoverController,
        onSelectTab: @escaping (DashboardTab) -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.engine = engine
        self.settings = settings
        self.popover = popover
        self.onSelectTab = onSelectTab
        self.onOpenSettings = onOpenSettings
        super.init()

        popover.statusBarButtonFramesProvider = { [weak self] in
            self?.allStatusItemScreenFrames() ?? []
        }

        rebuildItems()
        bindSettings()
    }

    public func toggleFromHotkey() {
        popover.toggle(relativeTo: unifiedItem?.button ?? individualItems.values.first?.button ?? lastAnchorButton)
    }

    public func openDashboard(tab: DashboardTab) {
        onSelectTab(tab)
        popover.show(relativeTo: unifiedItem?.button ?? individualItems.values.first?.button ?? lastAnchorButton)
    }

    private func allStatusItemScreenFrames() -> [NSRect] {
        var buttons: [NSStatusBarButton] = []
        if let b = unifiedItem?.button { buttons.append(b) }
        for item in individualItems.values { if let b = item.button { buttons.append(b) } }
        return buttons.compactMap { b in
            b.window?.convertToScreen(b.convert(b.bounds, to: nil))
        }
    }

    private func bindSettings() {
        Publishers.CombineLatest3(settings.$menuBarMode, settings.$unifiedPillMetrics, settings.$individualMetrics)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _ in
                self?.rebuildItems()
                self?.render(snapshot: self?.engine.snapshot ?? .empty)
            }
            .store(in: &cancellables)

        Publishers.CombineLatest4(
            settings.$compactMenuBar,
            settings.$showSparklinesInMenuBar,
            settings.$colorizeMenuBar,
            settings.$useNetworkBits
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _, _, _, _ in
            self?.render(snapshot: self?.engine.snapshot ?? .empty)
        }
        .store(in: &cancellables)
    }

    public func rebuildItems() {
        let mode = settings.menuBarMode
        let needsUnified = (mode == .unifiedPill || mode == .both)
        let needsIndividual = (mode == .individualItems || mode == .both)

        if needsUnified {
            if unifiedItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.autosaveName = "in4.unified"
                if let btn = item.button {
                    btn.target = self
                    btn.action = #selector(handleUnifiedClick(_:))
                    btn.sendAction(on: [.leftMouseDown, .rightMouseUp])
                    btn.imagePosition = .imageOnly
                }
                unifiedItem = item
            }
        } else if let item = unifiedItem {
            NSStatusBar.system.removeStatusItem(item)
            unifiedItem = nil
        }

        let desired = needsIndividual ? Set(settings.individualMetrics) : Set<MenuBarMetric>()
        for (metric, item) in individualItems where !desired.contains(metric) {
            NSStatusBar.system.removeStatusItem(item)
            individualItems.removeValue(forKey: metric)
        }

        for metric in MenuBarMetric.allCases where desired.contains(metric) {
            if individualItems[metric] == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.autosaveName = "in4.\(metric.rawValue)"
                if let btn = item.button {
                    btn.target = self
                    btn.action = #selector(handleIndividualClick(_:))
                    btn.sendAction(on: [.leftMouseDown, .rightMouseUp])
                    btn.imagePosition = .imageOnly
                    btn.identifier = NSUserInterfaceItemIdentifier(metric.rawValue)
                }
                individualItems[metric] = item
            }
        }
    }

    public func render(snapshot: TelemetrySnapshot) {
        if let btn = unifiedItem?.button {
            btn.image = MenuBarRenderers.renderUnifiedPill(
                snapshot: snapshot,
                metrics: settings.unifiedPillMetrics,
                cpuHistory: engine.cpuHistory.values,
                activeAlerts: engine.activeAlertCount,
                settings: settings,
                isDarkMenuBar: isDark(btn)
            )
            btn.toolTip = "in4 · CPU \(TelemetryFormat.percent(snapshot.cpu.totalUsage)) · RAM \(TelemetryFormat.percent(snapshot.memory.usedPercent)) · ⌃⌥I"
        }

        for (metric, item) in individualItems {
            guard let btn = item.button else { continue }
            let history: [Double] = switch metric {
            case .cpu: engine.cpuHistory.values
            case .memory: engine.memoryHistory.values
            case .gpu: engine.gpuHistory.values
            default: []
            }
            btn.image = MenuBarRenderers.renderIndividualItem(
                metric: metric,
                snapshot: snapshot,
                history: history,
                settings: settings,
                isDarkMenuBar: isDark(btn)
            )
            btn.toolTip = "in4 · \(metric.title)"
        }
    }

    @objc private func handleUnifiedClick(_ sender: NSStatusBarButton) {
        if isRightClick() { showContextMenu(for: sender); return }
        onSelectTab(.overview)
        lastAnchorButton = sender
        popover.toggle(relativeTo: sender)
    }

    @objc private func handleIndividualClick(_ sender: NSStatusBarButton) {
        if isRightClick() { showContextMenu(for: sender); return }
        if let raw = sender.identifier?.rawValue, let metric = MenuBarMetric(rawValue: raw) {
            onSelectTab(metric.targetTab)
        }
        if popover.isVisible && lastAnchorButton === sender {
            popover.close()
        } else {
            lastAnchorButton = sender
            popover.show(relativeTo: sender)
        }
    }

    private func isRightClick() -> Bool {
        guard let ev = NSApp.currentEvent else { return false }
        return ev.type == .rightMouseUp || ev.modifierFlags.contains(.control)
    }

    private func isDark(_ button: NSStatusBarButton) -> Bool {
        button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private func showContextMenu(for button: NSStatusBarButton) {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open in4 Dashboard (⌃⌥I)", action: #selector(menuOpenDashboard), keyEquivalent: "")

        let hudItem = NSMenuItem(title: settings.showFloatingHUD ? "Hide Floating Mini HUD" : "Show Floating Mini HUD", action: #selector(menuToggleHUD), keyEquivalent: "")
        menu.addItem(hudItem)
        menu.addItem(NSMenuItem.separator())

        let modeMenu = NSMenu()
        for mode in MenuBarDisplayMode.allCases {
            let mi = NSMenuItem(title: mode.title, action: #selector(menuSetMode(_:)), keyEquivalent: "")
            mi.representedObject = mode.rawValue
            mi.state = (settings.menuBarMode == mode) ? .on : .off
            mi.target = self
            modeMenu.addItem(mi)
        }
        let modeParent = NSMenuItem(title: "Menu Bar Layout", action: nil, keyEquivalent: "")
        modeParent.submenu = modeMenu
        menu.addItem(modeParent)

        let compactItem = NSMenuItem(title: "Compact Notch-Friendly Pill", action: #selector(menuToggleCompact), keyEquivalent: "")
        compactItem.state = settings.compactMenuBar ? .on : .off
        menu.addItem(compactItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Copy System Summary", action: #selector(menuCopySummary), keyEquivalent: "")
        menu.addItem(withTitle: "Export Snapshot JSON…", action: #selector(menuExport), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Quit in4", action: #selector(menuQuit), keyEquivalent: "q")

        for item in menu.items { item.target = self }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func menuOpenDashboard() { openDashboard(tab: .overview) }
    @objc private func menuToggleHUD() { settings.showFloatingHUD.toggle() }
    @objc private func menuToggleCompact() { settings.compactMenuBar.toggle() }
    @objc private func menuCopySummary() { engine.copySystemSummary() }
    @objc private func menuExport() { popover.close(); engine.exportSnapshotJSON() }
    @objc private func menuOpenSettings() { popover.close(); onOpenSettings() }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    @objc private func menuSetMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = MenuBarDisplayMode(rawValue: raw) {
            settings.menuBarMode = mode
        }
    }
}
