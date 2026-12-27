import AppKit
import Combine
import Foundation

@MainActor
public final class TelemetryEngine: ObservableObject {
    public static let shared = TelemetryEngine()

    public let systemInfo: StaticSystemInfo
    @Published public private(set) var snapshot: TelemetrySnapshot = .empty
    @Published public private(set) var alerts: [AlertEvent] = []
    @Published public private(set) var isPinging = false
    @Published public private(set) var isFetchingPublicIP = false
    @Published public private(set) var publicIP: String?
    @Published public private(set) var lastPingMs: Double?

    // Rolling histories (120 samples)
    @Published public private(set) var cpuHistory = RingBuffer<Double>(capacity: 120)
    @Published public private(set) var memoryHistory = RingBuffer<Double>(capacity: 120)
    @Published public private(set) var gpuHistory = RingBuffer<Double>(capacity: 120)
    @Published public private(set) var netDownHistory = RingBuffer<Double>(capacity: 120)
    @Published public private(set) var netUpHistory = RingBuffer<Double>(capacity: 120)
    @Published public private(set) var diskReadHistory = RingBuffer<Double>(capacity: 120)
    @Published public private(set) var diskWriteHistory = RingBuffer<Double>(capacity: 120)
    @Published public private(set) var powerHistory = RingBuffer<Double>(capacity: 120)

    public var isDashboardVisible = false {
        didSet {
            if oldValue != isDashboardVisible {
                rescheduleTimer()
                if isDashboardVisible { triggerSample(includeProcesses: true) }
            }
        }
    }

    public var isHUDVisible = false {
        didSet {
            if oldValue != isHUDVisible { rescheduleTimer() }
        }
    }

    public var activeIntervalSeconds: Double {
        let s = SettingsStore.shared
        return max(0.5, (isDashboardVisible || isHUDVisible) ? s.activeInterval : s.backgroundInterval)
    }

    public var activeAlertCount: Int { alerts.filter { !$0.isDismissed }.count }

    private let samplingQueue = DispatchQueue(label: "com.dofoo.in4.telemetry", qos: .utility)
    private let cpuCollector: CPUCollector
    private let memoryCollector: MemoryCollector
    private let networkCollector = NetworkCollector()
    private let diskCollector = DiskCollector()
    private let batteryCollector = BatteryCollector()
    private let gpuCollector: GPUAndSensorsCollector
    private let processCollector = ProcessCollector()
    private let alertEngine = AlertEngine()

    private var timer: Timer?
    private var tickCount = 0
    private var isSampling = false
    private var cachedTopCPU: [ProcessSnapshot] = []
    private var cachedTopMem: [ProcessSnapshot] = []
    private var cancellables = Set<AnyCancellable>()
    private var onSnapshotUpdate: ((TelemetrySnapshot) -> Void)?

    private init() {
        let info = SystemInfoCollector.load()
        self.systemInfo = info
        self.cpuCollector = CPUCollector(perfLevels: info.perfLevels)
        self.memoryCollector = MemoryCollector(totalMemoryBytes: info.totalMemoryBytes)
        self.gpuCollector = GPUAndSensorsCollector(chipName: info.chipName)

        let settings = SettingsStore.shared
        Publishers.CombineLatest(settings.$activeInterval, settings.$backgroundInterval)
            .dropFirst()
            .sink { [weak self] _, _ in self?.rescheduleTimer() }
            .store(in: &cancellables)
    }

    public func setSnapshotObserver(_ handler: @escaping (TelemetrySnapshot) -> Void) {
        self.onSnapshotUpdate = handler
    }

    public func start() {
        alertEngine.requestNotificationPermissionIfNeeded()
        triggerSample(includeProcesses: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.triggerSample(includeProcesses: true)
        }
        rescheduleTimer()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func refreshNow() { triggerSample(includeProcesses: true) }

    public func probePing() {
        guard !isPinging else { return }
        isPinging = true
        Task {
            let ms = await NetworkCollector.probePingMs(host: "1.1.1.1")
            await MainActor.run {
                self.lastPingMs = ms
                self.isPinging = false
            }
        }
    }

    public func fetchPublicIP() {
        guard !isFetchingPublicIP else { return }
        isFetchingPublicIP = true
        Task {
            let ip = await NetworkCollector.fetchPublicIP()
            await MainActor.run {
                self.publicIP = ip
                self.isFetchingPublicIP = false
            }
        }
    }

    public func dismissAlert(_ id: UUID) {
        if let idx = alerts.firstIndex(where: { $0.id == id }) { alerts[idx].isDismissed = true }
    }

    public func clearAlerts() { alerts.removeAll() }

    public func copySystemSummary() {
        let text = snapshot.markdownSummary(system: systemInfo, useBits: SettingsStore.shared.useNetworkBits)
        ProcessActions.copyToClipboard(text)
    }

    public func exportSnapshotJSON() {
        let panel = NSSavePanel()
        panel.title = "Export in4 Telemetry Snapshot"
        panel.nameFieldStringValue = "in4-snapshot-\(Self.fileTimestamp()).json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }

        struct Payload: Codable {
            let exportedAt: Date
            let system: StaticSystemInfo
            let snapshot: TelemetrySnapshot
            let recentAlerts: [AlertEvent]
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(Payload(exportedAt: Date(), system: systemInfo, snapshot: snapshot, recentAlerts: alerts)) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func rescheduleTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: activeIntervalSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.tickCount += 1
                self.triggerSample(includeProcesses: self.isDashboardVisible || (self.tickCount % 3 == 0))
            }
        }
    }

    private func triggerSample(includeProcesses: Bool) {
        guard !isSampling else { return }
        isSampling = true

        let prevCPU = cachedTopCPU
        let prevMem = cachedTopMem
        let cpuCol = cpuCollector, memCol = memoryCollector, netCol = networkCollector
        let diskCol = diskCollector, batCol = batteryCollector, gpuCol = gpuCollector, procCol = processCollector

        samplingQueue.async { [weak self] in
            var snap = TelemetrySnapshot()
            snap.timestamp = Date()
            snap.uptimeSeconds = SystemInfoCollector.uptimeSeconds()
            snap.cpu = cpuCol.sample()
            snap.memory = memCol.sample()
            snap.network = netCol.sample()
            snap.disk = diskCol.sample()
            snap.battery = batCol.sample()
            snap.gpu = gpuCol.sample()

            if includeProcesses {
                let procs = procCol.sample(limit: 24)
                snap.topCPUProcesses = procs.topCPU
                snap.topMemoryProcesses = procs.topMemory
            } else {
                snap.topCPUProcesses = prevCPU
                snap.topMemoryProcesses = prevMem
            }

            let health = Self.computeHealth(for: snap)
            snap.healthScore = health.score
            snap.healthSummary = health.summary

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSampling = false
                if includeProcesses {
                    self.cachedTopCPU = snap.topCPUProcesses
                    self.cachedTopMem = snap.topMemoryProcesses
                }
                self.apply(snap)
            }
        }
    }

    private func apply(_ snap: TelemetrySnapshot) {
        snapshot = snap
        cpuHistory.append(snap.cpu.totalUsage)
        memoryHistory.append(snap.memory.usedPercent)
        gpuHistory.append(snap.gpu.deviceUtilization ?? 0)
        netDownHistory.append(snap.network.downloadBytesPerSec)
        netUpHistory.append(snap.network.uploadBytesPerSec)
        diskReadHistory.append(snap.disk.readBytesPerSec)
        diskWriteHistory.append(snap.disk.writeBytesPerSec)
        if let w = snap.battery.displayPowerWatts { powerHistory.append(w) }

        let fired = alertEngine.evaluate(snapshot: snap, settings: SettingsStore.shared)
        if !fired.isEmpty {
            alerts.insert(contentsOf: fired, at: 0)
            if alerts.count > 50 { alerts = Array(alerts.prefix(50)) }
        }
        onSnapshotUpdate?(snap)
    }

    private nonisolated static func computeHealth(for s: TelemetrySnapshot) -> (score: Int, summary: String) {
        var score = 100
        var reasons: [String] = []

        if s.cpu.totalUsage >= 90 { score -= 24; reasons.append("CPU saturated") }
        else if s.cpu.totalUsage >= 75 { score -= 12; reasons.append("Heavy CPU load") }

        switch s.memory.pressure {
        case .critical: score -= 30; reasons.append("Critical RAM pressure")
        case .warning: score -= 15; reasons.append("Elevated RAM pressure")
        case .nominal where s.memory.usedPercent >= 88: score -= 10; reasons.append("High RAM usage")
        default: break
        }

        switch s.gpu.thermalLevel {
        case .critical: score -= 30; reasons.append("Critical thermals")
        case .serious: score -= 18; reasons.append("Thermal throttling")
        case .fair: score -= 6
        case .nominal: break
        }

        if s.battery.isPresent && !s.battery.isPluggedIn && s.battery.chargePercent <= 15 {
            score -= 10; reasons.append("Low battery")
        }
        if let root = s.disk.volumes.first(where: { $0.mountPoint == "/" }),
           Double(root.availableBytes) / 1_000_000_000.0 < 10 {
            score -= 15; reasons.append("Disk nearly full")
        }

        let clamped = max(0, min(100, score))
        return (clamped, reasons.first ?? (clamped >= 90 ? "All systems calm" : "Moderate activity"))
    }

    private static func fileTimestamp() -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        return df.string(from: Date())
    }
}
