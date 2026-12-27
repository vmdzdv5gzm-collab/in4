import Foundation
import IOKit

public final class DiskCollector: @unchecked Sendable {
    private var prev: (readBytes: UInt64, writeBytes: UInt64, readOps: UInt64, writeOps: UInt64, time: TimeInterval)?

    public func sample() -> DiskMetrics {
        var metrics = DiskMetrics()
        let now = ProcessInfo.processInfo.systemUptime

        if let cur = readIOStatistics() {
            metrics.ioAvailable = true
            metrics.totalReadBytes = cur.readBytes
            metrics.totalWriteBytes = cur.writeBytes

            if let p = prev {
                let dt = max(0.1, now - p.time)
                if cur.readBytes >= p.readBytes { metrics.readBytesPerSec = Double(cur.readBytes - p.readBytes) / dt }
                if cur.writeBytes >= p.writeBytes { metrics.writeBytesPerSec = Double(cur.writeBytes - p.writeBytes) / dt }
                if cur.readOps >= p.readOps { metrics.readIOPS = Double(cur.readOps - p.readOps) / dt }
                if cur.writeOps >= p.writeOps { metrics.writeIOPS = Double(cur.writeOps - p.writeOps) / dt }
            }
            prev = (cur.readBytes, cur.writeBytes, cur.readOps, cur.writeOps, now)
        }

        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
            .volumeIsInternalKey, .volumeLocalizedFormatDescriptionKey
        ]

        if let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: [.skipHiddenVolumes]) {
            var seen = Set<String>()
            var volumes: [VolumeInfo] = []
            for url in urls where seen.insert(url.path).inserted {
                guard let rv = try? url.resourceValues(forKeys: keys) else { continue }
                let total = UInt64(max(0, rv.volumeTotalCapacity ?? 0))
                guard total > 0 else { continue }
                let avail = min(
                    total,
                    rv.volumeAvailableCapacityForImportantUsage.map { UInt64(max(0, $0)) }
                        ?? UInt64(max(0, rv.volumeAvailableCapacity ?? 0))
                )
                volumes.append(VolumeInfo(
                    name: rv.volumeName ?? url.lastPathComponent,
                    mountPoint: url.path,
                    fileSystem: rv.volumeLocalizedFormatDescription ?? "APFS",
                    totalBytes: total,
                    availableBytes: avail,
                    usedBytes: total > avail ? total - avail : 0,
                    isInternal: rv.volumeIsInternal ?? false
                ))
            }
            volumes.sort { lhs, rhs in
                if lhs.mountPoint == "/" { return true }
                if rhs.mountPoint == "/" { return false }
                return lhs.isInternal != rhs.isInternal ? lhs.isInternal : lhs.totalBytes > rhs.totalBytes
            }
            metrics.volumes = volumes
        }

        return metrics
    }

    private func readIOStatistics() -> (readBytes: UInt64, writeBytes: UInt64, readOps: UInt64, writeOps: UInt64)? {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOBlockStorageDriver"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var rB: UInt64 = 0, wB: UInt64 = 0, rO: UInt64 = 0, wO: UInt64 = 0
        var found = false
        var svc = IOIteratorNext(iterator)
        while svc != 0 {
            defer { IOObjectRelease(svc); svc = IOIteratorNext(iterator) }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any],
                  let stats = dict["Statistics"] as? [String: Any] else { continue }
            rB &+= (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            wB &+= (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
            rO &+= (stats["Operations (Read)"] as? NSNumber)?.uint64Value ?? 0
            wO &+= (stats["Operations (Write)"] as? NSNumber)?.uint64Value ?? 0
            found = true
        }
        return found ? (rB, wB, rO, wO) : nil
    }
}
