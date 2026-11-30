import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

struct OrbitNetworkSettings: Codable, Equatable {
    enum DNS: String, Codable, CaseIterable, Identifiable {
        case cloudflare, quad9, google, custom
        var id: String { rawValue }
        var title: String {
            switch self { case .cloudflare: return "Cloudflare"; case .quad9: return "Quad9"; case .google: return "Google"; case .custom: return "Свой DNS" }
        }
        var addresses: [String] {
            switch self {
            case .cloudflare: return ["1.1.1.1", "1.0.0.1"]
            case .quad9: return ["9.9.9.9", "149.112.112.112"]
            case .google: return ["8.8.8.8", "8.8.4.4"]
            case .custom: return []
            }
        }
    }
    enum DNSMode: String, Codable, CaseIterable, Identifiable {
        case plain, doh, fake, split
        var id: String { rawValue }
        var title: String { switch self { case .plain: return "Обычный DNS через VPN"; case .doh: return "DNS over HTTPS через VPN"; case .fake: return "FakeDNS + DoH (экспериментально)"; case .split: return "Раздельный DNS (экспериментально)" } }
    }
    enum DomainStrategy: String, Codable, CaseIterable, Identifiable {
        case asIs = "AsIs", ipIfNonMatch = "IPIfNonMatch", ipOnDemand = "IPOnDemand"
        var id: String { rawValue }
    }
    enum Target: String, Codable, CaseIterable, Identifiable {
        case proxy, block, direct
        var id: String { rawValue }
    }
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case domain, ip, port, fullDomain, geoip, geosite, network, protocolType
        var id: String { rawValue }
    }
    struct Rule: Codable, Identifiable, Equatable {
        var id = UUID()
        var kind: Kind = .domain
        var value = ""
        var target: Target = .proxy
        var enabled = true
    }
    var dns: DNS = .cloudflare
    var customDNS = ""
    // Optional for backwards-compatible decoding of already saved v1 settings.
    var dnsMode: DNSMode? = nil
    var customDoH: String? = nil
    // DoH-specific options; plain DNS and experimental FakeDNS retain their behavior.
    var dohFallback: DNS? = nil
    var dohTimeoutMs: Int? = nil
    var dohCacheEnabled: Bool? = nil
    var effectiveDoHTimeout: Int { dohTimeoutMs ?? 5000 }
    var effectiveDoHCache: Bool { dohCacheEnabled ?? true }
    var domainStrategy: DomainStrategy? = nil
    var quietLogs: Bool? = nil
    enum Bridge: String, Codable, CaseIterable, Identifiable {
        case outline, hev
        var id: String { rawValue }
        var title: String { self == .outline ? "Outline" : "HEV Socks5 Tunnel (экспериментальный)" }
    }
    enum Engine: String, Codable, CaseIterable, Identifiable {
        case xray, ferrum, singBox, mihomo, automatic
        var id: String { rawValue }
        var title: String { switch self { case .xray: return "Xray"; case .ferrum: return "Ferrum"; case .singBox: return "sing-box"; case .mihomo: return "Mihomo"; case .automatic: return "Автоматически" } }
    }
    var engineChoice: Engine? = nil
    var effectiveEngine: Engine { engineChoice ?? .xray }
    var nativeCompatible: Bool {
        effectiveDNSMode == .plain && !effectiveSmartRouting && !effectiveStrictProtection
        && !rules.contains(where: { $0.enabled }) && effectiveTransport.isDefault
        && effectiveDomainStrategy == .asIs && !sniffing
    }
    var ferrumStartupProbe: Bool? = nil
    var smartRouting: Bool? = nil
    var effectiveSmartRouting: Bool { (smartRouting ?? true) && !effectiveStrictProtection && effectiveDNSMode != .fake }
    var bridgeChoice: Bridge? = nil
    var effectiveBridge: Bridge { bridgeChoice ?? .outline }
    // Optional for backwards-compatible decoding. Strict protection is opt-in.
    var strictProtection: Bool? = nil
    var effectiveStrictProtection: Bool { strictProtection ?? false }
    var automaticRecovery: Bool? = nil
    var transportOptions: OrbitTransportOptions? = nil
    var effectiveTransport: OrbitTransportOptions { transportOptions ?? .init() }
    var effectiveRecovery: Bool { automaticRecovery ?? true }
    var effectiveDNSMode: DNSMode { dnsMode ?? .plain }
    var effectiveDomainStrategy: DomainStrategy { domainStrategy ?? .asIs }
    var effectiveQuietLogs: Bool { quietLogs ?? true }
    static let virtualDNS = "198.18.0.53"
    func dohEndpoint() throws -> String {
        switch dns {
        case .cloudflare: return "https://1.1.1.1/dns-query"
        case .quad9: return "https://dns.quad9.net/dns-query"
        case .google: return "https://dns.google/dns-query"
        case .custom:
            guard let raw = customDoH?.trimmingCharacters(in: .whitespacesAndNewlines),
                  raw.utf8.count <= 2048, let url = URLComponents(string: raw),
                  url.scheme == "https", let host = url.host, !host.isEmpty,
                  url.user == nil, url.password == nil, url.fragment == nil,
                  url.query == nil, !url.path.isEmpty, url.path != "/",
                  url.port == nil || url.port == 443,
                  !raw.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }) else { throw Invalid.settings }
            return raw
        }
    }
    func fallbackDoHEndpoint() throws -> String? {
        guard effectiveDNSMode == .doh, let fallback = dohFallback else { return nil }
        guard fallback != .custom, fallback != dns else { throw Invalid.settings }
        var copy = self
        copy.dns = fallback
        let endpoint = try copy.dohEndpoint()
        guard endpoint != (try dohEndpoint()) else { throw Invalid.settings }
        return endpoint
    }
    func tunnelDNSServers() throws -> [String] {
        if effectiveDNSMode != .plain { _ = try dohEndpoint(); return [Self.virtualDNS] }
        return try dnsServers()
    }
    var mtu = 1400
    var adaptiveMTU: Bool? = nil
    var wifiMTU: Int? = nil
    var cellularMTU: Int? = nil
    func resolvedForNetwork(_ kind: String?) -> Self {
        var copy = self
        if adaptiveMTU == true {
            switch kind {
            case "wifi": copy.mtu = wifiMTU ?? mtu
            case "cellular": copy.mtu = cellularMTU ?? mtu
            default: break
            }
        }
        // The extension receives a fixed effective MTU for this session.
        copy.adaptiveMTU = nil; copy.wifiMTU = nil; copy.cellularMTU = nil
        return copy
    }
    var sniffing = false
    var rules: [Rule] = []
    static let storageKey = "orbit.network.settings.v1"
    static let optionKey = "orbitNetworkSettings"
    enum Invalid: LocalizedError {
        case settings
        var errorDescription: String? { "Некорректные сетевые настройки или правило маршрутизации" }
    }
    static func ipFamily(_ text: String) -> Int32? {
        var v4 = in_addr(), v6 = in6_addr()
        if text.withCString({ inet_pton(AF_INET, $0, &v4) }) == 1 { return AF_INET }
        if text.withCString({ inet_pton(AF_INET6, $0, &v6) }) == 1 { return AF_INET6 }
        return nil
    }
    func dnsServers() throws -> [String] {
        let values = dns == .custom ? customDNS.split(whereSeparator: { $0 == "," || $0.isWhitespace }).map(String.init) : dns.addresses
        guard (1...4).contains(values.count), values.allSatisfy({ Self.ipFamily($0) != nil }) else { throw Invalid.settings }
        return values
    }
    func validate() throws {
        guard (1280...1500).contains(mtu), rules.count <= 100,
              [wifiMTU, cellularMTU].compactMap({ $0 }).allSatisfy({ (1280...1500).contains($0) }) else { throw Invalid.settings }
        _ = try tunnelDNSServers()
        guard (2000...8000).contains(effectiveDoHTimeout) else { throw Invalid.settings }
        _ = try fallbackDoHEndpoint()
        if [.singBox, .mihomo].contains(effectiveEngine), !nativeCompatible { throw Invalid.settings }
        if effectiveEngine == .ferrum, effectiveDNSMode != .plain { throw Invalid.settings }
        if effectiveDNSMode == .split {
            guard effectiveSmartRouting, !effectiveStrictProtection, effectiveEngine != .ferrum else { throw Invalid.settings }
        }
        if effectiveStrictProtection {
            guard !rules.contains(where: { $0.enabled && $0.target == .direct }) else { throw Invalid.settings }
        }
        if effectiveDNSMode == .fake {
            guard sniffing, effectiveDomainStrategy == .asIs, !rules.contains(where: { $0.enabled && ($0.target == .direct || $0.kind == .ip || $0.kind == .geoip) }) else { throw Invalid.settings }
        }
        for rule in rules where rule.enabled {
            let value = rule.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, value.utf8.count <= 253 else { throw Invalid.settings }
            switch rule.kind {
            case .domain, .fullDomain:
                guard sniffing, value.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({
                    !$0.isEmpty && $0.count <= 63 && !$0.hasPrefix("-") && !$0.hasSuffix("-") &&
                    $0.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 }
                }) else { throw Invalid.settings }
            case .ip:
                let parts = value.split(separator: "/", omittingEmptySubsequences: false)
                guard (1...2).contains(parts.count), let family = Self.ipFamily(String(parts[0])) else { throw Invalid.settings }
                if parts.count == 2 {
                    guard let n = Int(parts[1]), (0...(family == AF_INET ? 32 : 128)).contains(n) else { throw Invalid.settings }
                }
            case .geoip, .geosite:
                guard (rule.kind != .geosite || sniffing), value.utf8.count <= 64,
                      value.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95 }) else { throw Invalid.settings }
            case .network:
                guard ["tcp", "udp", "tcp,udp"].contains(value.lowercased()) else { throw Invalid.settings }
            case .protocolType:
                guard sniffing, ["http", "tls", "quic"].contains(value.lowercased()) else { throw Invalid.settings }
            case .port:
                let parts = value.split(separator: "-", omittingEmptySubsequences: false)
                guard (1...2).contains(parts.count), let low = Int(parts[0]), (1...65535).contains(low) else { throw Invalid.settings }
                if parts.count == 2 { guard let high = Int(parts[1]), (low...65535).contains(high) else { throw Invalid.settings } }
            }
        }
    }
    static func loadValidated() throws -> OrbitNetworkSettings {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return Self() }
        return try decode(data)
    }
    static func load() -> OrbitNetworkSettings {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let value = try? JSONDecoder().decode(Self.self, from: data),
              (try? value.validate()) != nil else { return Self() }
        return value
    }
    func encoded() throws -> Data { try validate(); return try JSONEncoder().encode(self) }
    static func decode(_ data: Data?) throws -> Self {
        guard let data else { return Self() }
        let value = try JSONDecoder().decode(Self.self, from: data)
        try value.validate()
        return value
    }
    func config(_ original: [String: Any], port: Int) throws -> [String: Any] {
        try validate()
        guard (1...65535).contains(port),
              let outbounds = original["outbounds"] as? [[String: Any]], outbounds.count == 1,
              var proxy = outbounds.first,
              let proto = proxy["protocol"] as? String, OrbitProfile.jsonProtocols.contains(proto) else { throw Invalid.settings }
        // Never allow imported top-level inbounds, routing, logs or API listeners.
        // Explicit user rules are applied in their displayed order.
        let effectiveOutbounds = try effectiveTransport.apply(original)
        proxy = effectiveOutbounds[0]
        var inbound: [String: Any] = ["tag": "orbit-socks-in", "listen": "127.0.0.1", "port": port, "protocol": "socks", "settings": ["auth": "noauth", "udp": true, "userLevel": 0]]
        if sniffing || effectiveSmartRouting {
            let overrides = effectiveDNSMode == .fake ? ["fakedns", "http", "tls", "quic"] : ["http", "tls", "quic"]
            inbound["sniffing"] = ["enabled": true, "destOverride": overrides, "routeOnly": true]
        }
        var routeRules: [[String: Any]] = []
        // The resolver and all captured classic DNS traffic take precedence over user DIRECT rules.
        // Generated DoH requests must never be matched by user rules or recursively hijacked.
        if effectiveDNSMode != .plain {
            if effectiveDNSMode == .split {
                routeRules.append(["type": "field", "inboundTag": ["orbit-resolver-ru"], "outboundTag": "orbit-dns-direct"])
            }
            routeRules.append(["type": "field", "inboundTag": ["orbit-resolver"], "outboundTag": "orbit-proxy"])
            routeRules.append(["type": "field", "inboundTag": ["orbit-socks-in"], "port": "53", "network": "tcp,udp", "outboundTag": "orbit-dns"])
        } else {
            routeRules.append(["type": "field", "inboundTag": ["orbit-socks-in"], "port": "53", "network": "tcp,udp", "outboundTag": "orbit-proxy"])
        }
        if effectiveDNSMode == .fake {
            // With AsIs, this matches unmapped synthetic IPs, not recovered domains.
            routeRules.append(["type": "field", "ip": ["198.19.0.0/16", "fdfe:dcba:9876::/48"], "outboundTag": "orbit-block"])
        }
        for rule in rules where rule.enabled {
            let value = rule.value.trimmingCharacters(in: .whitespacesAndNewlines)
            var entry: [String: Any] = ["type": "field", "outboundTag": "orbit-" + rule.target.rawValue]
            switch rule.kind {
            case .domain: entry["domain"] = ["domain:" + value.lowercased()]
            case .fullDomain: entry["domain"] = ["full:" + value.lowercased()]
            case .geoip: entry["ip"] = ["geoip:" + value.lowercased()]
            case .geosite: entry["domain"] = ["geosite:" + value.lowercased()]
            case .network: entry["network"] = value.lowercased()
            case .protocolType: entry["protocol"] = [value.lowercased()]
            case .ip: entry["ip"] = [value]
            case .port: entry["port"] = value
            }
            routeRules.append(entry)
        }
        // Explicit rules and captured DNS take precedence over the built-in geographic policy.
        if effectiveSmartRouting {
            routeRules.append(["type": "field", "domain": ["domain:t.me", "domain:telegram.org", "domain:youtube.com", "domain:googlevideo.com", "domain:ytimg.com", "domain:instagram.com", "domain:discord.com", "domain:discordapp.com", "domain:openai.com", "domain:chatgpt.com"], "outboundTag": "orbit-proxy"])
            var domains = ["domain:ru", "domain:xn--p1ai", "domain:su", "domain:vk.com", "domain:yandex.com"]
            // Use categories only if they exist in the exact bundled catalog.
            if let url = Bundle.main.url(forResource: "orbit-geo-catalog", withExtension: "json"),
               let bytes = try? Data(contentsOf: url),
               let catalog = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] {
                let sites = (catalog["geosite"] as? [String] ?? []).map { $0.uppercased() }
                for category in ["CATEGORY-RU", "TLD-RU"] where sites.contains(category) { domains.append("geosite:" + category.lowercased()) }
                routeRules.append(["type": "field", "domain": domains, "outboundTag": "orbit-direct"])
                if (catalog["geoip"] as? [String] ?? []).contains(where: { $0.uppercased() == "RU" }) {
                    routeRules.append(["type": "field", "ip": ["geoip:ru"], "outboundTag": "orbit-direct"])
                }
            } else {
                routeRules.append(["type": "field", "domain": domains, "outboundTag": "orbit-direct"])
            }
        }
        var out: [[String: Any]] = [proxy, ["tag": "orbit-block", "protocol": "blackhole"], ["tag": "orbit-direct", "protocol": "freedom"]] + Array(effectiveOutbounds.dropFirst())
        var root: [String: Any] = [
            "inbounds": [inbound],
            "routing": ["domainStrategy": effectiveDomainStrategy.rawValue, "rules": routeRules],
            "log": ["loglevel": effectiveQuietLogs ? "none" : "warning", "access": "none"]
        ]
        if effectiveDNSMode != .plain {
            out.append(["tag": "orbit-dns", "protocol": "dns", "settings": ["rules": [
                ["action": "hijack", "qType": "1,28"],
                ["action": "return", "rCode": 0]
            ]]])
            let realResolver: [String: Any] = ["address": try dohEndpoint(), "tag": "orbit-resolver", "timeoutMs": effectiveDNSMode == .doh ? effectiveDoHTimeout : 5000]
            var resolvers: [[String: Any]] = [realResolver]
            let fallback = try fallbackDoHEndpoint()
            if let fallback {
                // Both resolvers use the same explicitly proxied inbound tag.
                // No local/system/plain DNS fallback is inserted.
                resolvers.append(["address": fallback, "tag": "orbit-resolver", "timeoutMs": effectiveDoHTimeout])
            }
            if effectiveDNSMode == .split {
                // A fixed DNS-only redirect avoids a system bootstrap lookup for this DoH hostname.
                // Only this resolver's tagged requests can use this outbound.
                out.append(["tag": "orbit-dns-direct", "protocol": "freedom", "settings": ["redirect": "77.88.8.8:443"]])
                resolvers.insert(["address": "https://common.dot.dns.yandex.net/dns-query",
                                  "tag": "orbit-resolver-ru", "domains": ["domain:ru","domain:xn--p1ai","domain:su","domain:vk.com","domain:yandex.com"],
                                  "skipFallback": true, "finalQuery": true, "timeoutMs": 5000], at: 0)
            }
            if effectiveDNSMode == .fake {
                // Keep pool disjoint from the tunnel /24 and virtual DNS address.
                resolvers.insert(["address": "fakedns"], at: 0)
                root["fakedns"] = [
                    ["ipPool": "198.19.0.0/16", "poolSize": 4096],
                    ["ipPool": "fdfe:dcba:9876::/48", "poolSize": 4096]
                ]
            }
            root["dns"] = ["tag": "orbit-resolver", "servers": resolvers,
                "disableFallback": effectiveDNSMode != .fake && effectiveDNSMode != .split && fallback == nil, "queryStrategy": "UseIP", "useSystemHosts": false]
            if effectiveDNSMode == .doh, var dns = root["dns"] as? [String: Any] {
                dns["disableCache"] = !effectiveDoHCache
                // Keep queries sequential; no parallel duplicate requests.
                root["dns"] = dns
            }
            if effectiveDNSMode == .split, var dns = root["dns"] as? [String: Any] {
                dns["disableFallbackIfMatch"] = true
                root["dns"] = dns
            }
        }
        root["outbounds"] = out
        return root
    }
}
