import Foundation

/// Opt-in local overrides. No protocol, server address, credential, SNI or
/// REALITY key is replaced. Incompatible transports retain their original settings.
struct OrbitTransportOptions: Codable, Equatable {
    enum Fingerprint: String, Codable, CaseIterable, Identifiable {
        case profile, chrome, firefox, safari, random
        var id: String { rawValue }
    }
    enum Mux: String, Codable, CaseIterable, Identifiable {
        case profile, disabled, enabled
        var id: String { rawValue }
    }
    var fingerprint: Fingerprint = .profile
    var mux: Mux = .profile
    var fragmentation = false
    var xhttpPadding = false
    var xhttpXmux = false
    var grpcMultiMode: Bool? = nil
    var isDefault: Bool { self == Self() }
    var revision: String? {
        isDefault ? nil : ["v2", fingerprint.rawValue, mux.rawValue, String(fragmentation), String(xhttpPadding), String(xhttpXmux), grpcMultiMode.map { $0 ? "on" : "off" } ?? "profile"].joined(separator: ":")
    }

    /// Returns only the effective proxy and optional internal dialer dependency.
    /// The freedom dialer is NOT a fallback outbound for ordinary user traffic.
    func apply(_ original: [String: Any]) throws -> [[String: Any]] {
        guard let source = original["outbounds"] as? [[String: Any]], source.count == 1,
              var proxy = source.first, let proto = proxy["protocol"] as? String,
              OrbitProfile.jsonProtocols.contains(proto) else { throw OrbitProfile.Failure.invalid }
        var stream = proxy["streamSettings"] as? [String: Any] ?? [:]
        let security = (stream["security"] as? String ?? "").lowercased()
        let network = (stream["network"] as? String ?? "tcp").lowercased()
        let tcpTLS = ["tcp", "raw", "ws", "httpupgrade", "grpc"].contains(network) && security == "tls"
        if fingerprint != .profile, ["tls", "reality"].contains(security) {
            let key = security == "tls" ? "tlsSettings" : "realitySettings"
            if var tls = stream[key] as? [String: Any] {
                tls["fingerprint"] = fingerprint.rawValue
                stream[key] = tls
            }
        }
        // Vision and XHTTP have independent multiplexing constraints.
        if mux != .profile, ["vless", "vmess", "trojan", "shadowsocks"].contains(proto),
           ["tcp", "raw", "ws", "httpupgrade"].contains(network) {
            let settings = proxy["settings"] as? [String: Any] ?? [:]
            let flow = settings["flow"] as? String ?? ""
            let vnext = settings["vnext"] as? [[String: Any]] ?? []
            let users = vnext.flatMap { $0["users"] as? [[String: Any]] ?? [] }
            let vision = flow.contains("vision") || users.contains { ($0["flow"] as? String ?? "").contains("vision") }
            if !vision {
                var value = proxy["mux"] as? [String: Any] ?? [:]
                value["enabled"] = mux == .enabled
                if mux == .enabled { value["concurrency"] = 4 }
                proxy["mux"] = value
            }
        }
        if ["xhttp", "splithttp"].contains(network),
           var http = stream["xhttpSettings"] as? [String: Any] ?? stream["splithttpSettings"] as? [String: Any],
           http["extra"] == nil {
            if xhttpPadding { http["xPaddingBytes"] = "100-1000" }
            if xhttpXmux {
                var xmux = http["xmux"] as? [String: Any] ?? [:]
                xmux.removeValue(forKey: "maxConnections")
                xmux["maxConcurrency"] = "8-16"
                http["xmux"] = xmux
            }
            if stream["xhttpSettings"] != nil { stream["xhttpSettings"] = http }
            else { stream["splithttpSettings"] = http }
        }
        if let multi = grpcMultiMode, network == "grpc" {
            var grpc = stream["grpcSettings"] as? [String: Any] ?? [:]
            grpc["multiMode"] = multi
            stream["grpcSettings"] = grpc
        }
        var dependency: [String: Any]?
        if fragmentation && tcpTLS {
            var sockopt = stream["sockopt"] as? [String: Any] ?? [:]
            if sockopt["dialerProxy"] == nil {
                sockopt["dialerProxy"] = "orbit-fragment-dialer"
                stream["sockopt"] = sockopt
                dependency = ["tag": "orbit-fragment-dialer", "protocol": "freedom",
                              "settings": ["fragment": ["packets": "tlshello", "length": "100-200", "interval": "5-10"]]]
            }
        }
        if !stream.isEmpty { proxy["streamSettings"] = stream }
        proxy["tag"] = "orbit-proxy"
        return [proxy] + (dependency.map { [$0] } ?? [])
    }
}
