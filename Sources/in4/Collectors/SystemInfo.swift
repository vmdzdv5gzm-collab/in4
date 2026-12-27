import Darwin
import Foundation

public enum SystemInfoCollector {
    public static func load() -> StaticSystemInfo {
        let hostName = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        let modelID = sysctlString("hw.model") ?? "Mac"
        let chip = sysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
        let osVer = friendlyOSVersion()
        let mem = sysctlUInt64("hw.memsize") ?? ProcessInfo.processInfo.physicalMemory
        let logical = Int(sysctlInt32("hw.logicalcpu") ?? Int32(ProcessInfo.processInfo.processorCount))
        let physical = Int(sysctlInt32("hw.physicalcpu") ?? Int32(logical))

        var perfLevels: [PerfLevelInfo] = []
        let levelCount = Int(sysctlInt32("hw.nperflevels") ?? 0)
        if levelCount > 0 {
            for idx in 0..<levelCount {
                let name = sysctlString("hw.perflevel\(idx).name") ?? "Level \(idx)"
                let cores = Int(sysctlInt32("hw.perflevel\(idx).logicalcpu") ?? sysctlInt32("hw.perflevel\(idx).physicalcpu") ?? 0)
                if cores > 0 {
                    perfLevels.append(PerfLevelInfo(name: name, coreCount: cores))
                }
            }
        }

        #if arch(arm64)
        let arch = "arm64"
        #elseif arch(x86_64)
        let arch = "x86_64"
        #else
        let arch = "unknown"
        #endif

        return StaticSystemInfo(
            hostName: hostName,
            modelIdentifier: modelID,
            chipName: chip,
            osVersion: osVer,
            totalMemoryBytes: mem,
            logicalCoreCount: max(1, logical),
            physicalCoreCount: max(1, physical),
            perfLevels: perfLevels,
            architecture: arch
        )
    }

    public static func uptimeSeconds() -> TimeInterval {
        var boottime = timeval()
        var size = MemoryLayout<timeval>.stride
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        guard sysctl(&mib, 2, &boottime, &size, nil, 0) == 0, boottime.tv_sec > 0 else {
            return ProcessInfo.processInfo.systemUptime
        }
        let bootDate = Date(timeIntervalSince1970: TimeInterval(boottime.tv_sec) + TimeInterval(boottime.tv_usec) / 1_000_000.0)
        return max(0, Date().timeIntervalSince(bootDate))
    }

    private static func friendlyOSVersion() -> String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    static func sysctlString(_ name: String) -> String? {
        var size: size_t = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sysctlInt32(_ name: String) -> Int32? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.stride
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }

    static func sysctlUInt64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.stride
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }
}
