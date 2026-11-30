import Foundation
import XrayMobileAdapter
import OrbitCore

/// Uses the same existing SOCKS/packet bridge, so the established network
/// lifecycle, iOS routing, fail-closed handling and recovery stay in one place.
final class FerrumEngine: ProxyEngine {
    private let api = XrayV3API()
    private var core: XrayCore?
    private var port: Int?
    func start(profile: String, settings: OrbitNetworkSettings) throws -> Int {
        guard core == nil else { throw TunnelFailure.busy }
        // The Go-specific DNS hijacker must never be silently replaced.
        guard settings.effectiveDNSMode == .plain else { throw TunnelFailure.invalidConfig }
        let input = try OrbitConfigEngine.canonical(profile)
        let converted: String
        if input.hasPrefix("{") { converted = input }
        else {
            let format: XrayProfileFormat?
            switch input.components(separatedBy: "://").first?.lowercased() {
            case "vless": format = .vless
            case "vmess": format = .vmess
            case "trojan": format = .trojan
            case "ss": format = .shadowsocks2022
            case "hy2", "hysteria2": format = .hysteria2
            case "socks": format = .socks
            case "http", "https": format = .http
            default: format = nil
            }
            if let format, let imported = try? XrayProfileImporter.profile(from: input, format: format) {
                guard let root = try JSONSerialization.jsonObject(with: Data(imported.configJSON.utf8)) as? [String: Any],
                      let out = root["outbounds"] as? [[String: Any]]
                else { throw TunnelFailure.invalidConfig }
                let proxies = out.filter { !["freedom","direct","blackhole","dns"].contains($0["protocol"] as? String ?? "") }
                guard proxies.count == 1, let proxy = proxies.first else { throw TunnelFailure.invalidConfig }
                converted = String(decoding: try JSONSerialization.data(withJSONObject: ["outbounds": [proxy]]), as: UTF8.self)
            } else { converted = try api.convertShareLinks(input) }
        }
        let original = try OrbitConfigEngine.singleOutboundJSON(converted)
        let port = try api.freePort()
        var config = try settings.config(original, port: port)
        // Keep captured DNS requests routed through the proxy as on Xray.
        config["dns"] = ["servers": try settings.dnsServers()]
        config["log"] = ["loglevel": settings.effectiveQuietLogs ? "none" : "warning"]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: config), as: UTF8.self)
        let probe: XrayStartupProbeOptions? = settings.ferrumStartupProbe == true ? .init(url: "https://www.gstatic.com/generate_204", timeoutMs: 5000, outboundTag: "orbit-proxy") : nil
        let instance = try XrayCore(configJSON: json, geodataSearchDirectory: OrbitGeoStore.shared.assetDirectory, geodataSearchPolicy: .exclusive, startupProbe: probe)
        core = instance
        do { try instance.start() }
        catch { throw TunnelFailure.bridgeStart }
        guard OrbitextraListenerRunning(port) else { throw TunnelFailure.bridgeStart }
        self.port = port
        return port
    }
    func stop() throws {
        if let instance = core { try instance.stop(); core = nil; port = nil }
    }
    // This verifies the actual local SOCKS listener, not remote reachability.
    func running() -> Bool { core != nil && (port.map { OrbitextraListenerRunning($0) } ?? false) }
    func version() -> String? { "Ferrum 0.10.1" }
}

final class OrbitEngineSelector: ProxyEngine {
    private let xray = XrayEngine()
    private var active: ProxyEngine?
    private var poisoned = false
    var activeChoice: OrbitNetworkSettings.Engine? {
        if let native = active as? OrbitNativeEngine { return native.choice }
        if active is FerrumEngine { return .ferrum }
        if active is XrayEngine { return .xray }
        return nil
    }
    var activeName: String? { activeChoice?.title }
    func start(profile: String, settings: OrbitNetworkSettings) throws -> Int {
        try start(profile: profile, settings: settings, avoiding: [])
    }
    func start(profile: String, settings: OrbitNetworkSettings, avoiding: Set<OrbitNetworkSettings.Engine>) throws -> Int {
        guard active == nil, !poisoned else { throw TunnelFailure.busy }
        let candidates = try OrbitRustController.plan(profile: profile, settings: settings, avoiding: avoiding)
        var last: Error = TunnelFailure.invalidConfig
        for choice in candidates {
            let candidate: ProxyEngine
            switch choice {
            case .xray: candidate = xray
            case .ferrum: candidate = FerrumEngine()
            case .singBox, .mihomo: candidate = OrbitNativeEngine(choice)
            case .automatic: throw TunnelFailure.invalidConfig
            }
            // Keep ownership even when start throws. Never proceed to another
            // engine if cleanup fails.
            active = candidate
            do { return try candidate.start(profile: profile, settings: settings) }
            catch {
                last = error
                do { try candidate.stop(); active = nil }
                catch { poisoned = true; throw TunnelFailure.busy }
            }
        }
        throw last
    }
    func stop() throws {
        if let engine = active {
            do { try engine.stop(); active = nil }
            catch { poisoned = true; throw error }
        }
    }
    func running() -> Bool { active?.running() ?? false }
    func version() -> String? { active?.version() }
}
