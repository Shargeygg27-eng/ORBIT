import Foundation
import NetworkExtension
import SwiftyXrayKit
import XrayAppleTunnel
import XrayAppleShared
import XrayMobileAdapter
import CryptoKit

final class PacketTunnelProvider: XrayPacketTunnelProvider {
    private var goEngine: XRayTunnel?
    private var usesFerrum = false
    private var workingDirectory: URL?
    private let secureStore = XrayKeychainConfigStore()
    private var activeEngineName = "—"
    private var activeRoutingName = "—"
    private let startLock = NSLock()
    private var startGeneration: UInt64 = 0
    private func nextGeneration() -> UInt64 { startLock.lock(); defer { startLock.unlock() }; startGeneration &+= 1; return startGeneration }
    private func isCurrent(_ value: UInt64) -> Bool { startLock.lock(); defer { startLock.unlock() }; return startGeneration == value }

    private func fail(_ message: String) -> NSError {
        NSError(domain: "ORBIT", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let generation = nextGeneration()
        activeEngineName = "—"
        do { try OrbitAssetIntegrity.verify() } catch { completionHandler(fail("Нарушена целостность баз маршрутизации")); return }
        guard let link = options?["serverLink"] as? String else {
            completionHandler(fail("Отсутствует конфигурация сервера")); return
        }
        let selection = options?["engine"] as? String ?? "auto"
        let smart = (options?["routing"] as? String ?? "smart") == "smart"
        let fallback = (options?["fallback"] as? NSNumber)?.boolValue ?? true
        activeRoutingName = smart ? "Smart Routing" : "Global"
        let directDomains = options?["directDomains"] as? String ?? ""
        let proxyDomains = options?["proxyDomains"] as? String ?? ""
        let local = (options?["localNetwork"] as? NSNumber)?.boolValue ?? true
        let fingerprint = options?["fingerprint"] as? String ?? "profile"
        let multi = (options?["grpcMulti"] as? NSNumber)?.boolValue ?? false
        let probe = (options?["startupProbe"] as? NSNumber)?.boolValue ?? false
        let overrideJSON = options?["customJSON"] as? String ?? ""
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
                let json = try OrbitRouting.prepare(profile.configJSON, smart: smart, ferrum: true, directDomains: directDomains, proxyDomains: proxyDomains, local: local, fingerprint: fingerprint, grpcMulti: multi, overrideJSON: overrideJSON)
                let reference = XraySecureConfigReference.tunnel(UUID())
                try secureStore.store(configJSON: json, reference: reference)
                usesFerrum = true
                var ferrumOptions: [String: NSObject] = [XrayTunnelProviderMessage.configReferenceOptionKey: reference as NSString]
                if probe {
                    ferrumOptions[XrayTunnelProviderMessage.startupProbeEnabledOptionKey] = NSNumber(value: true)
                    ferrumOptions[XrayTunnelProviderMessage.startupProbeURLOptionKey] = "https://www.gstatic.com/generate_204" as NSString
                    ferrumOptions[XrayTunnelProviderMessage.startupProbeTimeoutMsOptionKey] = NSNumber(value: 5000)
                }
                super.startTunnel(options: ferrumOptions) { [weak self] error in
                    guard let self else { completionHandler(NSError(domain: "ORBIT", code: 15)); return }
                    try? self.secureStore.remove(reference: reference)
                    guard self.isCurrent(generation) else { completionHandler(self.fail("Подключение отменено")); return }
                    if error == nil { self.activeEngineName = "Ferrum"; completionHandler(nil); return }
                    if selection == "auto", fallback, overrideJSON.isEmpty, link.hasPrefix("vless://") || link.hasPrefix("vmess://") {
                        self.stopFerrumForFallback { [weak self] in
                            guard let self, self.isCurrent(generation) else { completionHandler(NSError(domain: "ORBIT", code: 15)); return }
                            var next = options ?? [:]; next["engine"] = "xray" as NSString
                            self.startTunnel(options: next, completionHandler: completionHandler)
                        }
                    } else { completionHandler(self.fail("Ferrum: не удалось запустить туннель")) }
                }
                return
            } catch {
                if selection != "auto" || !fallback || !overrideJSON.isEmpty {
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
                    let json = try OrbitRouting.prepare(imported, smart: smart, ferrum: false, directDomains: directDomains, proxyDomains: proxyDomains, local: local, fingerprint: fingerprint, grpcMulti: multi, overrideJSON: overrideJSON)
                    let bridge = XRayTunnel(packetFlow: self.packetFlow)
                    self.goEngine = bridge
                    let final = directory.appendingPathComponent("config.json")
                    defer { try? FileManager.default.removeItem(at: final) }
                    let sniffing = SniffingConfiguration(destOverride: ["http", "tls"], enabled: smart, routeOnly: true, domainsExcluded: [], metadataOnly: false)
                    try await bridge.run(dataDir: directory, config: .json(json), finalConfigPath: final, inboundSniffing: sniffing)
                    guard self.isCurrent(generation) else { await bridge.stop(); self.goEngine = nil; self.cleanDirectory(); completionHandler(self.fail("Подключение отменено")); return }
                    self.activeEngineName = "Xray"
                    completionHandler(nil)
                } catch {
                    await self.goEngine?.stop(); self.goEngine = nil
                    self.cleanDirectory()
                    completionHandler(self.fail("Xray: не удалось запустить туннель"))
                }
            }
        }
    }

    private func stopFerrumForFallback(_ done: @escaping () -> Void) {
        super.stopTunnel(with: .none, completionHandler: done)
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        if String(data: messageData, encoding: .utf8) == "orbit-state" {
            let payload = ["engine": activeEngineName, "routing": activeRoutingName, "version": usesFerrum ? "0.10.1" : ((try? SwiftyXray.xrayVersion()) ?? "—")]
            completionHandler?(try? JSONSerialization.data(withJSONObject: payload))
        } else if usesFerrum {
            super.handleAppMessage(messageData, completionHandler: completionHandler)
        } else { completionHandler?(nil) }
    }

    private func cleanDirectory() {
        if let directory = workingDirectory { try? FileManager.default.removeItem(at: directory) }
        workingDirectory = nil
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        _ = nextGeneration()
        activeEngineName = "—"
        if usesFerrum {
            super.stopTunnel(with: reason, completionHandler: completionHandler)
        } else {
            Task { await goEngine?.stop(); goEngine = nil; cleanDirectory(); completionHandler() }
        }
    }
}

enum OrbitRouting {
    private static func domainRules(_ value: String) -> [String] {
        Array(value.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == ";" }).prefix(128)).compactMap { part in
            let domain = String(part).trimmingCharacters(in: CharacterSet(charactersIn: "."))
            guard domain.utf8.count <= 253, domain.contains("."), domain.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 46 }) else { return nil }
            return "domain:" + domain
        }
    }

    static func prepare(_ json: String, smart: Bool, ferrum: Bool, directDomains: String, proxyDomains: String, local: Bool, fingerprint: String, grpcMulti: Bool, overrideJSON: String) throws -> String {
        guard var root = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { throw NSError(domain: "ORBIT", code: 12) }
        if !overrideJSON.isEmpty {
            guard overrideJSON.utf8.count <= 256 * 1024,
                  let custom = try JSONSerialization.jsonObject(with: Data(overrideJSON.utf8)) as? [String: Any],
                  let customOutbounds = custom["outbounds"] as? [[String: Any]], customOutbounds.count == 1
            else { throw NSError(domain: "ORBIT", code: 16) }
            root["outbounds"] = customOutbounds
        }
        guard var outbounds = root["outbounds"] as? [[String: Any]],
              let index = outbounds.firstIndex(where: { ["vless", "vmess", "trojan", "shadowsocks", "hysteria2", "hysteria", "wireguard"].contains($0["protocol"] as? String ?? "") })
        else { throw NSError(domain: "ORBIT", code: 12) }
        var proxy = outbounds.remove(at: index)
        let proxyTag = (proxy["tag"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "orbit-proxy"
        proxy["tag"] = proxyTag
        if var stream = proxy["streamSettings"] as? [String: Any] {
            if ["chrome", "firefox", "safari", "random"].contains(fingerprint), let security = stream["security"] as? String, ["tls", "reality"].contains(security) {
                let key = security == "tls" ? "tlsSettings" : "realitySettings"
                var tls = stream[key] as? [String: Any] ?? [:]; tls["fingerprint"] = fingerprint; stream[key] = tls
            }
            if grpcMulti, stream["network"] as? String == "grpc" {
                var grpc = stream["grpcSettings"] as? [String: Any] ?? [:]; grpc["multiMode"] = true; stream["grpcSettings"] = grpc
            }
            proxy["streamSettings"] = stream
        }
        outbounds.removeAll { ["orbit-direct", proxyTag].contains($0["tag"] as? String ?? "") }
        outbounds.insert(proxy, at: 0)
        if smart { outbounds.append(["protocol": "freedom", "tag": "orbit-direct", "settings": [:]]) }
        root["outbounds"] = outbounds
        var rules: [[String: Any]] = []
        if smart {
            let explicitProxy = domainRules(proxyDomains)
            if !explicitProxy.isEmpty { rules.append(["type": "field", "domain": explicitProxy, "outboundTag": proxyTag]) }
            rules.append(["type": "field", "domain": ["domain:telegram.org", "domain:t.me", "domain:youtube.com", "domain:googlevideo.com", "domain:instagram.com", "domain:discord.com", "domain:openai.com", "domain:chatgpt.com"], "outboundTag": proxyTag])
            let explicitDirect = domainRules(directDomains)
            if !explicitDirect.isEmpty { rules.append(["type": "field", "domain": explicitDirect, "outboundTag": "orbit-direct"]) }
            var domains = ["domain:ru", "domain:xn--p1ai", "domain:su", "domain:vk.com", "domain:yandex.com"]
            if Bundle.main.url(forResource: "geosite", withExtension: "dat") != nil { domains.append("geosite:category-ru") }
            rules.append(["type": "field", "domain": domains, "outboundTag": "orbit-direct"])
            if Bundle.main.url(forResource: "geoip", withExtension: "dat") != nil {
                rules.append(["type": "field", "ip": ["geoip:ru"], "outboundTag": "orbit-direct"])
            }
            if local { rules.append(["type": "field", "ip": ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "fc00::/7"], "outboundTag": "orbit-direct"]) }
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

enum OrbitAssetIntegrity {
    static func verify() throws {
        let bundle = Bundle.main
        guard let manifest = bundle.url(forResource: "OrbitAssets", withExtension: "sha256"),
              let content = try? String(contentsOf: manifest, encoding: .utf8) else { throw NSError(domain: "ORBIT.Integrity", code: 1) }
        for name in ["geoip", "geosite"] {
            guard let url = bundle.url(forResource: name, withExtension: "dat"),
                  let line = content.split(separator: "\n").first(where: { $0.hasSuffix(name + ".dat") }),
                  let expected = line.split(whereSeparator: { $0.isWhitespace }).first else { throw NSError(domain: "ORBIT.Integrity", code: 2) }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var hash = SHA256()
            while let data = try handle.read(upToCount: 128 * 1024), !data.isEmpty { hash.update(data: data) }
            let actual = hash.finalize().map { String(format: "%02x", $0) }.joined()
            guard actual == expected else { throw NSError(domain: "ORBIT.Integrity", code: 3) }
        }
    }
}
