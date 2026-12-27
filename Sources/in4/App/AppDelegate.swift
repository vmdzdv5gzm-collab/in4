import AppKit
import Combine
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private let engine = TelemetryEngine.shared
    private let settings = SettingsStore.shared
    private let router = DashboardRouter(initialTab: .overview)

    private var popover: PopoverController?
    private var statusBar: StatusBarController?
    private var floatingHUD: FloatingHUDController?
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let rootView = DashboardView(
            engine: engine,
            settings: settings,
            router: router,
            onOpenSettings: { [weak self] in self?.openSettingsWindow() },
            onClose: { [weak self] in self?.popover?.close() }
        )

        let pop = PopoverController(rootView: rootView) { [weak self] visible in
            self?.engine.isDashboardVisible = visible
        }
        pop.onKeyShortcut = { [weak self] event in
            self?.handleShortcut(event) ?? false
        }
        self.popover = pop

        let bar = StatusBarController(
            engine: engine,
            settings: settings,
            popover: pop,
            onSelectTab: { [weak self] tab in self?.router.selectedTab = tab },
            onOpenSettings: { [weak self] in self?.openSettingsWindow() }
        )
        self.statusBar = bar

        let hud = FloatingHUDController(
            engine: engine,
            settings: settings,
            onOpenTab: { [weak self] tab in self?.statusBar?.openDashboard(tab: tab) },
            onDismiss: { [weak self] in self?.settings.showFloatingHUD = false }
        )
        self.floatingHUD = hud
        hud.setVisible(settings.showFloatingHUD)
        engine.isHUDVisible = settings.showFloatingHUD

        settings.$showFloatingHUD
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] show in
                self?.floatingHUD?.setVisible(show)
                self?.engine.isHUDVisible = show
            }
            .store(in: &cancellables)

        bindGlobalHotkey()
        settings.$globalHotkeyEnabled
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.bindGlobalHotkey() }
            .store(in: &cancellables)

        engine.setSnapshotObserver { [weak self] snapshot in
            self?.statusBar?.render(snapshot: snapshot)
        }

        bar.render(snapshot: engine.snapshot)
        engine.start()
    }

    public func applicationWillTerminate(_ notification: Notification) {
        GlobalHotKeyManager.shared.unregister()
        engine.stop()
    }

    private func bindGlobalHotkey() {
        GlobalHotKeyManager.shared.register(enabled: settings.globalHotkeyEnabled) { [weak self] in
            self?.statusBar?.toggleFromHotkey()
        }
    }

    private func handleShortcut(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags == .command, let chars = event.charactersIgnoringModifiers?.lowercased() else { return false }

        switch chars {
        case "1": router.selectedTab = .overview; return true
        case "2": router.selectedTab = .cpu; return true
        case "3": router.selectedTab = .memory; return true
        case "4": router.selectedTab = .network; return true
        case "5": router.selectedTab = .disk; return true
        case "6": router.selectedTab = .battery; return true
        case "7": router.selectedTab = .gpu; return true
        case "8": router.selectedTab = .alerts; return true
        case "r": engine.refreshNow(); return true
        case "p": settings.popoverPinned.toggle(); return true
        case "h": settings.showFloatingHUD.toggle(); return true
        case ",": popover?.close(); openSettingsWindow(); return true
        default: return false
        }
    }

    public func openSettingsWindow() {
        if let win = settingsWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 510, height: 575),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "in4 Settings"
        win.center()
        win.isReleasedWhenClosed = false
        win.contentView = NSHostingView(rootView: SettingsView(settings: settings, engine: engine))
        self.settingsWindow = win
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
