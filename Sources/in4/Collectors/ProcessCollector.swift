import Darwin
import Foundation

public final class ProcessCollector: @unchecked Sendable {
    private var previousSamples: [Int32: (cpuNs: UInt64, wallNs: UInt64)] = [:]
    private let timebase: mach_timebase_info_data_t

    public init() {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        self.timebase = tb
    }

    public func sample(limit: Int = 25) -> (topCPU: [ProcessSnapshot], topMemory: [ProcessSnapshot]) {
        let nowNs = machToNs(mach_absolute_time())

        var pidCount = proc_listallpids(nil, 0)
        guard pidCount > 0 else { return ([], []) }

        var pids = [Int32](repeating: 0, count: Int(pidCount) + 64)
        let bytesWritten = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.stride))
        guard bytesWritten > 0 else { return ([], []) }
        pidCount = bytesWritten / Int32(MemoryLayout<Int32>.stride)

        struct RawEntry {
            let pid: Int32
            let cpuPercent: Double
            let rss: UInt64
            let threads: Int32
        }

        var nextPrev: [Int32: (UInt64, UInt64)] = [:]
        nextPrev.reserveCapacity(Int(pidCount))

        var entries: [RawEntry] = []
        entries.reserveCapacity(Int(pidCount))

        let taskSize = Int32(MemoryLayout<proc_taskinfo>.stride)
        for i in 0..<Int(pidCount) {
            let pid = pids[i]
            guard pid > 0 else { continue }
            var info = proc_taskinfo()
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, taskSize) == taskSize else { continue }

            let totalCpuNs = machToNs(info.pti_total_user &+ info.pti_total_system)
            nextPrev[pid] = (totalCpuNs, nowNs)

            var cpuPct = 0.0
            if let prev = previousSamples[pid], nowNs > prev.wallNs, totalCpuNs >= prev.cpuNs {
                cpuPct = min(1000.0, (Double(totalCpuNs - prev.cpuNs) / Double(nowNs - prev.wallNs)) * 100.0)
            }
            entries.append(RawEntry(pid: pid, cpuPercent: cpuPct, rss: info.pti_resident_size, threads: info.pti_threadnum))
        }
        previousSamples = nextPrev

        // Resolve paths & names ONLY for the top CPU/RAM winners (cuts syscall overhead ~95%)
        let topCPURaw = entries.sorted { $0.cpuPercent != $1.cpuPercent ? $0.cpuPercent > $1.cpuPercent : $0.rss > $1.rss }.prefix(limit)
        let topMemRaw = entries.sorted { $0.rss > $1.rss }.prefix(limit)

        var resolved: [Int32: ProcessSnapshot] = [:]
        let selfPid = getpid()

        func resolve(_ e: RawEntry) -> ProcessSnapshot? {
            if let cached = resolved[e.pid] { return cached }
            let path = readPath(pid: e.pid)
            let name = (e.pid == selfPid) ? "in4" : readName(pid: e.pid, path: path)
            guard !name.isEmpty else { return nil }
            let snap = ProcessSnapshot(pid: e.pid, name: name, path: path, cpuPercent: e.cpuPercent, memoryBytes: e.rss, threadCount: e.threads)
            resolved[e.pid] = snap
            return snap
        }

        return (topCPURaw.compactMap(resolve), topMemRaw.compactMap(resolve))
    }

    private func readPath(pid: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: Int(MAXPATHLEN * 4))
        return proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 ? String(cString: buf) : nil
    }

    private func readName(pid: Int32, path: String?) -> String {
        if let path, !path.isEmpty {
            let last = (path as NSString).lastPathComponent
            if !last.isEmpty { return last }
        }
        var buf = [CChar](repeating: 0, count: 256)
        return proc_name(pid, &buf, UInt32(buf.count)) > 0 ? String(cString: buf) : ""
    }

    private func machToNs(_ time: UInt64) -> UInt64 {
        let denom = UInt64(timebase.denom)
        guard denom > 0 else { return time }
        let numer = UInt64(timebase.numer)
        if numer == denom { return time }
        let product = time.multipliedFullWidth(by: numer)
        return denom.dividingFullWidth(product).quotient
    }
}
