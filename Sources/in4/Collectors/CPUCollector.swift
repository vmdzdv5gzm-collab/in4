import Darwin
import Foundation

public final class CPUCollector: @unchecked Sendable {
    private var previousTicks: [Int32] = []
    private var previousCoreCount = 0
    private let perfLevels: [PerfLevelInfo]

    public init(perfLevels: [PerfLevelInfo]) {
        self.perfLevels = perfLevels
    }

    public func sample() -> CPUMetrics {
        var metrics = CPUMetrics()

        var loadAvg = [Double](repeating: 0, count: 3)
        if getloadavg(&loadAvg, 3) == 3 {
            metrics.loadAverage1m = loadAvg[0]
            metrics.loadAverage5m = loadAvg[1]
            metrics.loadAverage15m = loadAvg[2]
        }

        var cpuCount: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var cpuInfoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &cpuInfo, &cpuInfoCount) == KERN_SUCCESS,
              let info = cpuInfo else {
            return metrics
        }
        defer {
            let bytes = vm_size_t(cpuInfoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), bytes)
        }

        let count = Int(cpuCount)
        let current = Array(UnsafeBufferPointer(start: info, count: Int(cpuInfoCount)))

        if previousCoreCount == count && previousTicks.count == current.count {
            var totalUser = 0.0, totalSys = 0.0, totalIdle = 0.0, totalNice = 0.0, totalAll = 0.0
            var cores: [CoreUsage] = []
            cores.reserveCapacity(count)
            var groupTotals: [String: (sum: Double, count: Int)] = [:]

            for i in 0..<count {
                let b = i * Int(CPU_STATE_MAX)
                let user = tickDelta(current[b + Int(CPU_STATE_USER)], previousTicks[b + Int(CPU_STATE_USER)])
                let sys = tickDelta(current[b + Int(CPU_STATE_SYSTEM)], previousTicks[b + Int(CPU_STATE_SYSTEM)])
                let idle = tickDelta(current[b + Int(CPU_STATE_IDLE)], previousTicks[b + Int(CPU_STATE_IDLE)])
                let nice = tickDelta(current[b + Int(CPU_STATE_NICE)], previousTicks[b + Int(CPU_STATE_NICE)])
                let sum = user + sys + idle + nice
                let group = perfGroupName(forCore: i)

                let usedPct = sum > 0 ? ((user + sys + nice) / sum) * 100.0 : 0
                cores.append(CoreUsage(id: i, usage: usedPct, perfGroupName: group))

                if sum > 0 {
                    var agg = groupTotals[group] ?? (0, 0)
                    agg.sum += usedPct
                    agg.count += 1
                    groupTotals[group] = agg

                    totalUser += user
                    totalSys += sys
                    totalIdle += idle
                    totalNice += nice
                    totalAll += sum
                }
            }

            if totalAll > 0 {
                metrics.userUsage = (totalUser / totalAll) * 100.0
                metrics.systemUsage = (totalSys / totalAll) * 100.0
                metrics.idleUsage = (totalIdle / totalAll) * 100.0
                metrics.totalUsage = min(100, max(0, ((totalUser + totalSys + totalNice) / totalAll) * 100.0))
            }

            metrics.cores = cores
            if !perfLevels.isEmpty {
                metrics.perfGroupAverages = perfLevels.compactMap { level in
                    guard let agg = groupTotals[level.name], agg.count > 0 else { return nil }
                    return PerfGroupUsage(name: level.name, coreCount: agg.count, usage: agg.sum / Double(agg.count))
                }
            } else if let agg = groupTotals["Core"], agg.count > 0 {
                metrics.perfGroupAverages = [PerfGroupUsage(name: "Core", coreCount: agg.count, usage: agg.sum / Double(agg.count))]
            }
        }

        previousTicks = current
        previousCoreCount = count
        return metrics
    }

    private func tickDelta(_ cur: Int32, _ prev: Int32) -> Double {
        Double(UInt32(bitPattern: cur) &- UInt32(bitPattern: prev))
    }

    private func perfGroupName(forCore index: Int) -> String {
        guard !perfLevels.isEmpty else { return "Core" }
        if perfLevels.count == 1 { return perfLevels[0].name }
        var cursor = 0
        for level in perfLevels.reversed() {
            cursor += level.coreCount
            if index < cursor { return level.name }
        }
        return perfLevels[0].name
    }
}
