import AppKit
import Carbon
import Darwin
import Foundation
import ServiceManagement

// MARK: - Process & System Quick Actions

public enum ProcessActions {
    private static let protectedNames: Set<String> = [
        "kernel_task", "launchd", "WindowServer", "loginwindow", "SystemUIServer", "Finder"
    ]

    public static func isProtected(pid: Int32, name: String) -> Bool {
        pid <= 1 || pid == getpid() || protectedNames.contains(name)
    }

    @discardableResult
    public static func terminate(pid: Int32, name: String = "", force: Bool = false) -> Bool {
        guard !isProtected(pid: pid, name: name) else { return false }
        return kill(pid, force ? SIGKILL : SIGTERM) == 0
    }

    public static func revealInFinder(path: String?) {
        guard let path, !path.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    public static func copyToClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    @MainActor
    public static func appIcon(for pid: Int32, path: String?) -> NSImage {
        if let icon = NSRunningApplication(processIdentifier: pid)?.icon {
            return icon
        }
        if let path, !path.isEmpty {
            return NSWorkspace.shared.icon(forFile: path)
        }
        return NSImage(systemSymbolName: "terminal", accessibilityDescription: nil) ?? NSImage()
    }
}

// MARK: - Launch at Login

@MainActor
public final class LaunchAtLoginManager: ObservableObject {
    public static let shared = LaunchAtLoginManager()
    @Published public private(set) var isEnabled: Bool = false
    @Published public private(set) var lastError: String?

    private init() { refresh() }

    public func refresh() {
        guard Bundle.main.bundleIdentifier != nil else { isEnabled = false; return }
        isEnabled = (SMAppService.mainApp.status == .enabled)
    }

    public func setEnabled(_ enabled: Bool) {
        guard Bundle.main.bundleIdentifier != nil else {
            lastError = "Run from in4.app to enable Launch at Login."
            return
        }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }
}

// MARK: - Global Hotkey (⌃⌥I — Zero Accessibility Permissions Needed)

@MainActor
public final class GlobalHotKeyManager {
    public static let shared = GlobalHotKeyManager()

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var action: (() -> Void)?

    private init() {}

    public func register(enabled: Bool, action: @escaping () -> Void) {
        self.action = action
        unregister()
        guard enabled else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return noErr }
                let mgr = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in mgr.action?() }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &handlerRef
        )
        guard status == noErr else { return }

        // 'in4!' signature, keyCode 34 ('I'), Control + Option
        let hotKeyID = EventHotKeyID(signature: 0x696E3421, id: 1)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_I),
            UInt32(controlKey | optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    public func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = handlerRef {
            RemoveEventHandler(handler)
            handlerRef = nil
        }
    }
}
