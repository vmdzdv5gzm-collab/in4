import CoreWLAN
import Darwin
import Foundation
import SystemConfiguration

public final class NetworkCollector: @unchecked Sendable {
    private var previousCounters: [String: (inBytes: UInt64, outBytes: UInt64)] = [:]
    private var previousTimestamp: TimeInterval?

    public func sample() -> NetworkMetrics {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = previousTimestamp.map { max(0.1, now - $0) }

        var metrics = NetworkMetrics()
        let primaryName = Self.primaryInterfaceName()
        let displayNames = Self.interfaceDisplayNames()

        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return metrics }
        defer { freeifaddrs(addrs) }

        struct Builder {
            var ipv4: String?
            var ipv6: String?
            var inBytes: UInt64?
            var outBytes: UInt64?
        }

        var builders: [String: Builder] = [:]
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ptr = cursor {
            let ifa = ptr.pointee
            cursor = ifa.ifa_next

            guard let rawName = ifa.ifa_name, let addr = ifa.ifa_addr else { continue }
            let flags = Int32(ifa.ifa_flags)
            if (flags & IFF_UP) == 0 || (flags & IFF_LOOPBACK) != 0 { continue }

            let name = String(cString: rawName)
            var b = builders[name] ?? Builder()

            switch Int32(addr.pointee.sa_family) {
            case AF_LINK:
                if let data = ifa.ifa_data {
                    let ifData = data.assumingMemoryBound(to: if_data.self).pointee
                    b.inBytes = UInt64(ifData.ifi_ibytes)
                    b.outBytes = UInt64(ifData.ifi_obytes)
                }
            case AF_INET:
                b.ipv4 = Self.numericHost(addr)
            case AF_INET6:
                if let ip = Self.numericHost(addr), !ip.hasPrefix("fe80:") { b.ipv6 = ip }
            default:
                break
            }
            builders[name] = b
        }

        var newCounters: [String: (UInt64, UInt64)] = [:]
        var interfaces: [NetworkInterfaceInfo] = []
        var totalDown = 0.0, totalUp = 0.0
        var totalIn: UInt64 = 0, totalOut: UInt64 = 0

        for (name, b) in builders {
            guard let inB = b.inBytes, let outB = b.outBytes else { continue }
            newCounters[name] = (inB, outB)

            let isPhysical = name.hasPrefix("en") || name.hasPrefix("pdp_ip") || name.hasPrefix("bridge")
            if inB == 0 && outB == 0 && b.ipv4 == nil && name != primaryName { continue }

            var inRate = 0.0, outRate = 0.0
            if let dt = elapsed, let prev = previousCounters[name] {
                if inB >= prev.inBytes { inRate = Double(inB - prev.inBytes) / dt }
                if outB >= prev.outBytes { outRate = Double(outB - prev.outBytes) / dt }
            }

            let isPrimary = (name == primaryName) || (primaryName == nil && b.ipv4 != nil && isPhysical)
            interfaces.append(NetworkInterfaceInfo(
                name: name,
                displayName: displayNames[name] ?? Self.fallbackDisplayName(for: name),
                ipv4: b.ipv4,
                ipv6: b.ipv6,
                bytesInPerSec: inRate,
                bytesOutPerSec: outRate,
                isPrimary: isPrimary
            ))

            if isPhysical {
                totalDown += inRate
                totalUp += outRate
                totalIn += inB
                totalOut += outB
            }
        }

        interfaces.sort { lhs, rhs in
            if lhs.isPrimary != rhs.isPrimary { return lhs.isPrimary }
            let l = lhs.bytesInPerSec + lhs.bytesOutPerSec
            let r = rhs.bytesInPerSec + rhs.bytesOutPerSec
            return l != r ? l > r : lhs.name < rhs.name
        }

        metrics.downloadBytesPerSec = totalDown
        metrics.uploadBytesPerSec = totalUp
        metrics.totalBytesIn = totalIn
        metrics.totalBytesOut = totalOut
        metrics.interfaces = interfaces
        metrics.wifi = Self.readWiFiInfo()

        if let primary = interfaces.first(where: \.isPrimary) ?? interfaces.first {
            metrics.primaryInterface = "\(primary.displayName) (\(primary.name))"
            metrics.localIP = primary.ipv4 ?? primary.ipv6 ?? "—"
        }

        previousCounters = newCounters
        previousTimestamp = now
        return metrics
    }

    public static func probePingMs(host: String = "1.1.1.1") async -> Double? {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/sbin/ping")
                p.arguments = ["-c", "1", "-t", "2", host]
                let pipe = Pipe()
                p.standardOutput = pipe
                p.standardError = Pipe()
                do {
                    try p.run()
                    p.waitUntilExit()
                    guard p.terminationStatus == 0 else { cont.resume(returning: nil); return }
                    let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    if let r = text.range(of: "time=") {
                        let num = text[r.upperBound...].prefix { $0.isNumber || $0 == "." }
                        cont.resume(returning: Double(num))
                        return
                    }
                } catch {}
                cont.resume(returning: nil)
            }
        }
    }

    public static func fetchPublicIP() async -> String? {
        guard let url = URL(string: "https://api.ipify.org") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 4.0)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let ip = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return (ip.isEmpty || ip.count > 45) ? nil : ip
    }

    private static func readWiFiInfo() -> WiFiInfo? {
        guard let iface = CWWiFiClient.shared().interface(), iface.powerOn() else { return nil }
        let rssi = iface.rssiValue()
        let rate = iface.transmitRate()
        guard rssi != 0 || rate > 0 else { return nil }
        let ch = iface.wlanChannel()
        let band: String
        switch ch?.channelBand {
        case .band2GHz: band = "2.4 GHz"
        case .band5GHz: band = "5 GHz"
        case .band6GHz: band = "6 GHz"
        default: band = "Wi-Fi"
        }
        return WiFiInfo(
            ssid: iface.ssid(),
            rssi: rssi,
            noise: iface.noiseMeasurement(),
            transmitRateMbps: rate,
            channel: ch?.channelNumber ?? 0,
            band: band
        )
    }

    private static func numericHost(_ addr: UnsafePointer<sockaddr>) -> String? {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else {
            return nil
        }
        return String(cString: host)
    }

    private static func primaryInterfaceName() -> String? {
        guard let store = SCDynamicStoreCreate(nil, "in4" as CFString, nil, nil),
              let dict = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any] else {
            return nil
        }
        return dict["PrimaryInterface"] as? String
    }

    private static func interfaceDisplayNames() -> [String: String] {
        var out: [String: String] = [:]
        guard let list = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return out }
        for iface in list {
            if let bsd = SCNetworkInterfaceGetBSDName(iface) as String?,
               let name = SCNetworkInterfaceGetLocalizedDisplayName(iface) as String? {
                out[bsd] = name
            }
        }
        return out
    }

    private static func fallbackDisplayName(for bsd: String) -> String {
        if bsd == "en0" { return "Wi-Fi" }
        if bsd.hasPrefix("en") { return "Ethernet" }
        if bsd.hasPrefix("bridge") { return "Bridge" }
        if bsd.hasPrefix("utun") { return "VPN" }
        return bsd
    }
}
