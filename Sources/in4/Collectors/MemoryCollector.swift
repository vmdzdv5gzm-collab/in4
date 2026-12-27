import Darwin
import Foundation

public final class MemoryCollector: @unchecked Sendable {
    private let totalMemoryBytes: UInt64
    private let pageSize: UInt64

    public init(totalMemoryBytes: UInt64) {
        self.totalMemoryBytes = totalMemoryBytes
        var ps: vm_size_t = 0
        host_page_size(mach_host_self(), &ps)
        self.pageSize = ps > 0 ? UInt64(ps) : 16384
    }

    public func sample() -> MemoryMetrics {
        var metrics = MemoryMetrics()
        metrics.totalBytes = totalMemoryBytes

        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        if kr == KERN_SUCCESS {
            let wired = UInt64(vm.wire_count) * pageSize
            let compressed = UInt64(vm.compressor_page_count) * pageSize
            let purgeable = UInt64(vm.purgeable_count) * pageSize
            let external = UInt64(vm.external_page_count) * pageSize
            let internalPages = UInt64(vm.internal_page_count) * pageSize

            // Matches macOS Activity Monitor: Used = App + Wired + Compressed
            let app = internalPages > purgeable ? (internalPages - purgeable) : 0
            let used = min(totalMemoryBytes, app + wired + compressed)
            let cached = min(totalMemoryBytes - used, external + purgeable)

            metrics.appBytes = app
            metrics.wiredBytes = wired
            metrics.compressedBytes = compressed
            metrics.cachedBytes = cached
            metrics.usedBytes = used
            metrics.availableBytes = totalMemoryBytes > used ? (totalMemoryBytes - used) : 0
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.stride
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
            metrics.swapTotalBytes = swap.xsu_total
            metrics.swapUsedBytes = swap.xsu_used
        }

        if let raw = SystemInfoCollector.sysctlInt32("kern.memorystatus_vm_pressure_level"),
           let level = MemoryPressureLevel(rawValue: Int(raw)) {
            metrics.pressure = level
        } else {
            let pct = metrics.usedPercent
            metrics.pressure = pct >= 90 ? .critical : (pct >= 78 ? .warning : .nominal)
        }

        return metrics
    }
}
