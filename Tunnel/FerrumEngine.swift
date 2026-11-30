import Foundation
import XrayMobileAdapter

/// Uses the same existing SOCKS/packet bridge, so the established network
/// lifecycle, iOS routing, fail-closed handling and recovery stay in one place.
final class FerrumEngine: ProxyEngine {
    private let api = XrayV3API()
    private var core: XrayCore?
    func start(profile: String, settings: OrbitNetworkSettings) throws -> Int {
        guard core == nil else { throw TunnelFailure.busy }
        // The Go-specific DNS hijacker must never be silently replaced.
        guard settings.effectiveDNSMode == .plain else { throw TunnelFailure.invalidConfig }
        let input = try OrbitProfile.coreInput(profile)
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
                      let out = root["outbounds"] as? [[String: Any]],
                      let proxy = out.first(where: { !["freedom","direct","blackhole","dns"].contains($0["protocol"] as? String ?? "") })
                else { throw TunnelFailure.invalidConfig }
                converted = String(decoding: try JSONSerialization.data(withJSONObject: ["outbounds": [proxy]]), as: UTF8.self)
            } else { converted = try api.convertShareLinks(input) }
        }
        guard let original = try JSONSerialization.jsonObject(with: Data(converted.utf8)) as? [String: Any] else { throw TunnelFailure.invalidConfig }
        let port = try api.freePort()
        var config = try settings.config(original, port: port)
        // Keep captured DNS requests routed through the proxy as on Xray.
        config["dns"] = ["servers": try settings.dnsServers()]
        config["log"] = ["loglevel": settings.effectiveQuietLogs ? "none" : "warning"]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: config), as: UTF8.self)
        let probe: XrayStartupProbeOptions? = settings.ferrumStartupProbe == true ? .init(url: "https://www.gstatic.com/generate_204", timeoutMs: 5000, outboundTag: "orbit-proxy") : nil
        let instance = try XrayCore(configJSON: json, geodataSearchDirectory: OrbitGeoStore.shared.assetDirectory, geodataSearchPolicy: .exclusive, startupProbe: probe)
        do { try instance.start(); core = instance }
        catch { try? instance.stop(); throw TunnelFailure.bridgeStart }
        return port
    }
    func stop() throws {
        if let instance = core { try instance.stop(); core = nil }
    }
    // SDK exposes start/stop, not a standalone running-state query for SOCKS.
    func running() -> Bool { core != nil }
    func version() -> String? { "Ferrum 0.10.1" }
}

final class OrbitEngineSelector: ProxyEngine {
    private let xray = XrayEngine()
    private var active: ProxyEngine?
    var activeName: String? { if let native = active as? OrbitNativeEngine { return native.choice.title }; return active is FerrumEngine ? "Ferrum" : active is XrayEngine ? "Xray" : nil }
    func start(profile: String, settings: OrbitNetworkSettings) throws -> Int {
        guard active == nil else { throw TunnelFailure.busy }
        if [.singBox, .mihomo].contains(settings.effectiveEngine) {
            let native = OrbitNativeEngine(settings.effectiveEngine)
            let port = try native.start(profile: profile, settings: settings)
            active = native
            return port
        }
        if settings.effectiveEngine == .automatic && settings.nativeCompatible {
            for choice in [OrbitNetworkSettings.Engine.singBox, .mihomo] {
                let native = OrbitNativeEngine(choice)
                do {
                    let port = try native.start(profile: profile, settings: settings)
                    active = native
                    return port
                } catch { try? native.stop() }
            }
        }
        if settings.effectiveEngine != .xray {
            let rust = FerrumEngine()
            do {
                let port = try rust.start(profile: profile, settings: settings)
                active = rust
                return port
            } catch {
                try? rust.stop()
                if settings.effectiveEngine == .ferrum { throw error }
            }
        }
        let port = try xray.start(profile: profile, settings: settings)
        active = xray
        return port
    }
    func stop() throws {
        if let engine = active { try engine.stop(); active = nil }
    }
    func running() -> Bool { active?.running() ?? false }
    func version() -> String? { active?.version() }
}
