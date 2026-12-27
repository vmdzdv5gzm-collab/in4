import AppKit
import SwiftUI

public final class DashboardRouter: ObservableObject {
    @Published public var selectedTab: DashboardTab
    @Published public var copiedToast = false

    public init(initialTab: DashboardTab = .overview) {
        self.selectedTab = initialTab
    }

    public func flashCopied() {
        copiedToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            self?.copiedToast = false
        }
    }
}

public struct DashboardView: View {
    @ObservedObject var engine: TelemetryEngine
    @ObservedObject var settings: SettingsStore
    @ObservedObject var router: DashboardRouter
    public let onOpenSettings: () -> Void
    public let onClose: () -> Void

    public var body: some View {
        let tabAccent = In4Palette.forTab(router.selectedTab)

        ZStack {
            VibrancyBackground(material: .popover, blendingMode: .behindWindow)

            // Subtle ambient top aura tinted to the active tab
            RadialGradient(
                colors: [tabAccent.opacity(0.11), .clear],
                center: .top,
                startRadius: 10,
                endRadius: 260
            )
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.25), value: router.selectedTab)

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 9)

                tabBar
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)

                Divider().opacity(0.32)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 10) {
                        switch router.selectedTab {
                        case .overview: OverviewTabView(engine: engine, settings: settings, router: router)
                        case .cpu: CPUTabView(engine: engine)
                        case .memory: MemoryTabView(engine: engine)
                        case .network: NetworkTabView(engine: engine, settings: settings)
                        case .disk: DiskTabView(engine: engine)
                        case .battery: BatteryTabView(engine: engine)
                        case .gpu: GPUTabView(engine: engine)
                        case .alerts: AlertsTabView(engine: engine, settings: settings)
                        }
                    }
                    .padding(12)
                }

                Divider().opacity(0.32)

                footer
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
        }
        .frame(width: 472, height: 616)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.22), Color.primary.opacity(0.12)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
    }

    private var header: some View {
        HStack(spacing: 10) {
            RingGaugeView(
                progress: Double(engine.snapshot.healthScore) / 100.0,
                color: In4Palette.forHealth(engine.snapshot.healthScore),
                lineWidth: 3.5,
                size: 36,
                centerText: "\(engine.snapshot.healthScore)"
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    In4Mark(size: 12)
                    Text("in4")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                    Text(engine.systemInfo.chipName)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                }

                Text(router.copiedToast
                     ? "Copied system summary to clipboard ✓"
                     : "\(engine.snapshot.healthSummary) · Up \(TelemetryFormat.uptime(engine.snapshot.uptimeSeconds))")
                    .font(.system(size: 10.5))
                    .foregroundStyle(router.copiedToast ? In4Palette.battery : .secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                headerBtn(
                    settings.showFloatingHUD ? "pip.fill" : "pip",
                    active: settings.showFloatingHUD,
                    help: settings.showFloatingHUD ? "Hide Floating Mini HUD (⌘H)" : "Show Floating Mini HUD (⌘H)"
                ) {
                    settings.showFloatingHUD.toggle()
                }

                headerBtn(
                    settings.popoverPinned ? "pin.fill" : "pin",
                    active: settings.popoverPinned,
                    help: settings.popoverPinned ? "Unpin Dashboard (⌘P)" : "Pin Dashboard Open (⌘P)"
                ) {
                    settings.popoverPinned.toggle()
                }

                headerBtn("doc.on.clipboard", help: "Copy System Summary") {
                    engine.copySystemSummary()
                    router.flashCopied()
                }

                headerBtn("gearshape", help: "Settings (⌘,)") {
                    onClose()
                    onOpenSettings()
                }

                headerBtn("power", help: "Quit in4") {
                    NSApp.terminate(nil)
                }
            }
        }
    }

    private func headerBtn(_ symbol: String, active: Bool = false, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(active ? In4Palette.cpu : .secondary)
                .frame(width: 25, height: 25)
                .background(Circle().fill(active ? In4Palette.cpu.opacity(0.16) : Color.primary.opacity(0.055)))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var tabBar: some View {
        HStack(spacing: 3) {
            ForEach(DashboardTab.allCases) { tab in
                let selected = (router.selectedTab == tab)
                let badge = (tab == .alerts) ? engine.activeAlertCount : 0
                let accent = In4Palette.forTab(tab)

                Button {
                    withAnimation(.easeOut(duration: 0.14)) { router.selectedTab = tab }
                } label: {
                    HStack(spacing: 3) {
                        Text(tab.shortTitle)
                            .font(.system(size: 10.5, weight: selected ? .bold : .medium))
                            .lineLimit(1)
                        if badge > 0 {
                            Text("\(min(9, badge))")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 13, height: 13)
                                .background(Circle().fill(In4Palette.critical))
                        }
                    }
                    .foregroundStyle(selected ? .primary : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selected ? accent.opacity(0.16) : .clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(selected ? accent.opacity(0.32) : .clear, lineWidth: 0.75)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.045)))
    }

    private var footer: some View {
        HStack {
            HStack(spacing: 5) {
                Circle().fill(In4Palette.battery).frame(width: 5.5, height: 5.5)
                Text("\(String(format: "%.1fs", settings.activeInterval)) · ⌘1–8 · ⌃⌥I")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer()

            Text("\(engine.systemInfo.osVersion) · \(engine.systemInfo.modelIdentifier)")
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)

            Spacer()

            HStack(spacing: 8) {
                Button {
                    onClose()
                    engine.exportSnapshotJSON()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Export Snapshot JSON")

                Button { engine.refreshNow() } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Refresh Now (⌘R)")
            }
        }
    }
}
