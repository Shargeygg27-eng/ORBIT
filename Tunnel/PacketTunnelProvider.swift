import Foundation
import NetworkExtension
import SwiftyXrayKit
import XrayAppleTunnel
import XrayAppleShared
import XrayMobileAdapter

final class PacketTunnelProvider: XrayPacketTunnelProvider {
    private var goEngine: XRayTunnel?
    private var usesFerrum = false
    private var workingDirectory: URL?
    private let secureStore = XrayKeychainConfigStore()

    private func fail(_ message: String) -> NSError {
        NSError(domain: "ORBIT", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        guard let link = options?["serverLink"] as? String else {
            completionHandler(fail("Отсутствует конфигурация сервера")); return
        }
        let selection = options?["engine"] as? String ?? "auto"
        let smart = (options?["routing"] as? String ?? "smart") == "smart"
        let fallback = (options?["fallback"] as? NSNumber)?.boolValue ?? true
        let format: XrayProfileFormat?
        switch link.components(separatedBy: "://").first?.lowercased() {
        case "vless": format = .vless
        case "vmess": format = .vmess
        case "trojan": format = .trojan
        case "ss": format = .shadowsocks2022
        case "hysteria2", "hy2": format = .hysteria2
        default: format = nil
        }
        if selection != "xray" {
            do {
                guard let format else { throw fail("Протокол не поддерживается Ferrum") }
                let profile = try XrayProfileImporter.profile(from: link, format: format, dnsServers: ["1.1.1.1"])
                let json = try OrbitRouting.prepare(profile.configJSON, smart: smart, ferrum: true)
                let reference = XraySecureConfigReference.tunnel(UUID())
                try secureStore.store(configJSON: json, reference: reference)
                usesFerrum = true
                super.startTunnel(options: [XrayTunnelProviderMessage.configReferenceOptionKey: reference as NSString]) { [weak self] error in
                    try? self?.secureStore.remove(reference: reference)
                    completionHandler(error == nil ? nil : NSError(domain: "ORBIT", code: 14, userInfo: [NSLocalizedDescriptionKey: "Ferrum: не удалось запустить туннель"]))
                }
                return
            } catch {
                if selection != "auto" || !fallback {
                    completionHandler(fail("Ferrum: конфигурация не поддерживается или недоступно защищённое хранилище")); return
                }
            }
        }
        guard link.hasPrefix("vless://") || link.hasPrefix("vmess://") else {
            completionHandler(fail("Xray поддерживает VLESS и VMess в этой сборке")); return
        }
        usesFerrum = false
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "192.0.2.1")
        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [.default()]
        settings.ipv4Settings = ipv4
        let ipv6 = NEIPv6Settings(addresses: ["fd00::1"], networkPrefixLengths: [64])
        ipv6.includedRoutes = [.default()]
        settings.ipv6Settings = ipv6
        settings.dnsSettings = NEDNSSettings(servers: ["1.1.1.1", "2606:4700:4700::1111"])
        settings.dnsSettings?.matchDomains = [""]
        settings.mtu = 1400
        setTunnelNetworkSettings(settings) { [weak self] error in
            if let error { completionHandler(error); return }
            guard let self else { completionHandler(NSError(domain: "ORBIT", code: 2)); return }
            Task {
                do {
                    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    self.workingDirectory = directory
                    for name in ["geoip", "geosite"] {
                        if let file = Bundle.main.url(forResource: name, withExtension: "dat") {
                            try FileManager.default.copyItem(at: file, to: directory.appendingPathComponent(name + ".dat"))
                        }
                    }
                    let imported = try SwiftyXray.xrayShareLinkToJson(url: link)
                    let json = try OrbitRouting.prepare(imported, smart: smart, ferrum: false)
                    let bridge = XRayTunnel(packetFlow: self.packetFlow)
                    self.goEngine = bridge
                    let final = directory.appendingPathComponent("config.json")
                    defer { try? FileManager.default.removeItem(at: final) }
                    let sniffing = SniffingConfiguration(destOverride: ["http", "tls"], enabled: smart, routeOnly: true, domainsExcluded: [], metadataOnly: false)
                    try await bridge.run(dataDir: directory, config: .json(json), finalConfigPath: final, inboundSniffing: sniffing)
                    completionHandler(nil)
                } catch {
                    await self.goEngine?.stop(); self.goEngine = nil
                    self.cleanDirectory()
                    completionHandler(self.fail("Xray: не удалось запустить туннель"))
                }
            }
        }
    }

    private func cleanDirectory() {
        if let directory = workingDirectory { try? FileManager.default.removeItem(at: directory) }
        workingDirectory = nil
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        if usesFerrum {
            super.stopTunnel(with: reason, completionHandler: completionHandler)
        } else {
            Task { await goEngine?.stop(); goEngine = nil; cleanDirectory(); completionHandler() }
        }
    }
}

enum OrbitRouting {
    static func prepare(_ json: String, smart: Bool, ferrum: Bool) throws -> String {
        guard var root = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              var outbounds = root["outbounds"] as? [[String: Any]],
              let index = outbounds.firstIndex(where: { ["vless", "vmess", "trojan", "shadowsocks", "hysteria2", "hysteria", "wireguard"].contains($0["protocol"] as? String ?? "") })
        else { throw NSError(domain: "ORBIT", code: 12) }
        var proxy = outbounds.remove(at: index)
        let proxyTag = (proxy["tag"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "orbit-proxy"
        proxy["tag"] = proxyTag
        outbounds.removeAll { ["orbit-direct", proxyTag].contains($0["tag"] as? String ?? "") }
        outbounds.insert(proxy, at: 0)
        if smart { outbounds.append(["protocol": "freedom", "tag": "orbit-direct", "settings": [:]]) }
        root["outbounds"] = outbounds
        var rules: [[String: Any]] = []
        if smart {
            rules.append(["type": "field", "domain": ["domain:telegram.org", "domain:t.me", "domain:youtube.com", "domain:googlevideo.com", "domain:instagram.com", "domain:discord.com", "domain:openai.com", "domain:chatgpt.com"], "outboundTag": proxyTag])
            var domains = ["domain:ru", "domain:xn--p1ai", "domain:su", "domain:vk.com", "domain:yandex.com"]
            if Bundle.main.url(forResource: "geosite", withExtension: "dat") != nil { domains.append("geosite:category-ru") }
            rules.append(["type": "field", "domain": domains, "outboundTag": "orbit-direct"])
            if Bundle.main.url(forResource: "geoip", withExtension: "dat") != nil {
                rules.append(["type": "field", "ip": ["geoip:ru"], "outboundTag": "orbit-direct"])
            }
            rules.append(["type": "field", "ip": ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "fc00::/7"], "outboundTag": "orbit-direct"])
        }
        rules.append(["type": "field", "network": "tcp,udp", "outboundTag": proxyTag])
        root["routing"] = ["domainStrategy": "AsIs", "rules": rules]
        if ferrum && smart, var inbounds = root["inbounds"] as? [[String: Any]] {
            for i in inbounds.indices where inbounds[i]["protocol"] as? String == "tun" {
                inbounds[i]["sniffing"] = ["enabled": true, "destOverride": ["http", "tls"], "routeOnly": true]
            }
            root["inbounds"] = inbounds
        }
        root["log"] = ["loglevel": "warning"]
        let data = try JSONSerialization.data(withJSONObject: root)
        guard let result = String(data: data, encoding: .utf8) else { throw NSError(domain: "ORBIT", code: 13) }
        return result
    }
}
