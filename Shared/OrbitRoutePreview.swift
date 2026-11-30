import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Offline preview of generated Xray routing. Never makes DNS queries.
/// Unknown earlier rules stop prediction rather than inventing a route.
enum OrbitRoutePreview {
    enum Match { case yes, no, unknown }
    static func address(_ value: String) -> [UInt8]? {
        var v4 = in_addr(), v6 = in6_addr()
        if value.withCString({ inet_pton(AF_INET, $0, &v4) }) == 1 { return withUnsafeBytes(of: &v4) { Array($0) } }
        if value.withCString({ inet_pton(AF_INET6, $0, &v6) }) == 1 { return withUnsafeBytes(of: &v6) { Array($0) } }
        return nil
    }
    static func matchesIP(_ input: [UInt8], _ rule: String) -> Match {
        if rule.hasPrefix("geoip:") { return .unknown }
        let parts = rule.split(separator: "/", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let bytes = address(String(parts[0])) else { return .unknown }
        guard bytes.count == input.count else { return .no }
        let bits = parts.count == 2 ? Int(parts[1]) : bytes.count * 8
        guard let bits, (0...bytes.count * 8).contains(bits) else { return .unknown }
        for i in 0..<bits {
            let shift = 7 - i % 8
            if ((bytes[i / 8] >> shift) & 1) != ((input[i / 8] >> shift) & 1) { return .no }
        }
        return .yes
    }
    static func any(_ values: [Match]) -> Match {
        if values.contains(where: { if case .yes = $0 { return true }; return false }) { return .yes }
        if values.contains(where: { if case .unknown = $0 { return true }; return false }) { return .unknown }
        return .no
    }
    static func preview(host: String, port: Int, transport: String, settings: OrbitNetworkSettings) throws -> String {
        var host = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if host.hasSuffix(".") { host.removeLast() }
        guard !host.isEmpty, host.utf8.count <= 253, (1...65535).contains(port), ["tcp","udp"].contains(transport) else { throw OrbitNetworkSettings.Invalid.settings }
        let ip = address(host)
        if ip == nil {
            guard host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ !$0.isEmpty && $0.count <= 63 && !$0.hasPrefix("-") && !$0.hasSuffix("-") && $0.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }) }) else { throw OrbitNetworkSettings.Invalid.settings }
        }
        let config = try settings.config(["outbounds": [["protocol": "vless"]]], port: 1080)
        guard let rules = (config["routing"] as? [String: Any])?["rules"] as? [[String: Any]] else { throw OrbitNetworkSettings.Invalid.settings }
        for (index, rule) in rules.enumerated() {
            if let tags = rule["inboundTag"] as? [String], !tags.contains("orbit-socks-in") { continue }
            if let net = rule["network"] as? String, !net.split(separator: ",").contains(Substring(transport)) { continue }
            if let raw = rule["port"] as? String {
                let parts = raw.split(separator: "-")
                guard let first = parts.first.flatMap({ Int($0) }), let last = parts.last.flatMap({ Int($0) }) else { return "Не определено: формат порта" }
                if port < first || port > last { continue }
            }
            var uncertain = false
            if let domains = rule["domain"] as? [String] {
                let result = any(domains.map { value in
                    if value.hasPrefix("geosite:") { return .unknown }
                    if ip != nil { return .unknown } // Sniffing may recover a domain.
                    if value.hasPrefix("full:") { return host == String(value.dropFirst(5)) ? .yes : .no }
                    if value.hasPrefix("domain:") {
                        let suffix = String(value.dropFirst(7))
                        return host == suffix || host.hasSuffix("." + suffix) ? .yes : .no
                    }
                    return .unknown
                })
                if case .no = result { continue }
                if case .unknown = result { uncertain = true }
            }
            if let ips = rule["ip"] as? [String] {
                let result = ip.map { bytes in any(ips.map { matchesIP(bytes, $0) }) } ?? (settings.effectiveDomainStrategy == .asIs ? .no : .unknown)
                if case .no = result { continue }
                if case .unknown = result { uncertain = true }
            }
            if rule["protocol"] != nil { uncertain = true }
            if uncertain { return "Не определено: правило №\(index + 1) требует GeoIP/GeoSite, Sniffing или DNS" }
            let target = rule["outboundTag"] as? String ?? ""
            let label = target == "orbit-dns" ? "DNS через VPN" : target.replacingOccurrences(of: "orbit-", with: "").uppercased()
            return label + " · правило №\(index + 1)"
        }
        return "PROXY · маршрут по умолчанию"
    }
}
