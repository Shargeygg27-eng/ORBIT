import Foundation
@main struct ConfigEngineChecks {
    static func main() throws {
        let link = "vless://11111111-1111-1111-1111-111111111111@example.org:443?security=tls&type=tcp"
        let json = #"{"outbounds":[{"protocol":"vless","settings":{"vnext":[{"address":"example.org","port":443}]},"streamSettings":{"security":"tls","tlsSettings":{"serverName":"example.org"}}}]}"#
        let config = try OrbitConfigEngine.outbound(link) { _ in json }
        let outbound = (config["outbounds"] as! [[String: Any]])[0]
        precondition((outbound["streamSettings"] as? [String: Any])?["security"] as? String == "tls")
        for bad in [#"{"outbounds":[{"protocol":"vless"},{"protocol":"trojan"}]}"#, #"{"outbounds":[{"protocol":"freedom"}]}"#, #"{"outbounds":[{"protocol":"vless","proxySettings":{"tag":"other"}}]}"#] {
            do { _ = try OrbitConfigEngine.singleOutboundJSON(bad); fatalError("accepted unsupported outbound") } catch {}
        }
        var settings = OrbitNetworkSettings()
        settings.engineChoice = .singBox
        do { try OrbitConfigEngine.validateSelection(link, settings: settings); fatalError("accepted incompatible settings") } catch {}
        settings.smartRouting = false
        try OrbitConfigEngine.validateSelection(link, settings: settings)
        let now = Date()
        let revision = OrbitNetworkObservation.policyRevision(settings)!
        let observations = (0..<30).map { index in
            OrbitNetworkObservation(episode: UUID(), date: now.addingTimeInterval(-Double(index) * 86400), network: "wifi", engine: "Xray", bridge: "Outline", mtu: 1400, policyRevision: revision)
        }
        let retained = OrbitNetworkObservation.recent(observations, now: now)
        precondition(retained.count == 24 && retained.last?.date == now)
        precondition(OrbitNetworkObservation.recent(observations, now: now.addingTimeInterval(31 * 86400)).isEmpty)
        settings.mtu = 1280
        precondition(OrbitNetworkObservation.policyRevision(settings) != revision)
        var a = OrbitTransportOptions(); a.fragmentation = true
        var b = a; b.grpcMultiMode = false
        precondition(a.revision != b.revision)
        var adaptive = OrbitNetworkSettings()
        adaptive.adaptiveMTU = true; adaptive.wifiMTU = 1450; adaptive.cellularMTU = 1280
        precondition(adaptive.resolvedForNetwork("wifi").mtu == 1450)
        precondition(adaptive.resolvedForNetwork("cellular").mtu == 1280)
        precondition(adaptive.resolvedForNetwork(nil).mtu == 1400)
        adaptive.wifiMTU = 100
        do { try adaptive.validate(); fatalError("accepted invalid MTU") } catch {}
        var routing = OrbitNetworkSettings(); routing.smartRouting = false; routing.sniffing = true
        routing.rules = [.init(kind: .domain, value: "example.org", target: .block)]
        precondition(try! OrbitRoutePreview.preview(host: "www.example.org", port: 443, transport: "tcp", settings: routing).hasPrefix("BLOCK"))
        precondition(try! OrbitRoutePreview.preview(host: "example.org", port: 53, transport: "udp", settings: routing).hasPrefix("PROXY"))
        routing.rules = [.init(kind: .ip, value: "192.0.2.0/24", target: .block)]
        precondition(try! OrbitRoutePreview.preview(host: "192.0.2.25", port: 443, transport: "tcp", settings: routing).hasPrefix("BLOCK"))
        precondition(try! OrbitRoutePreview.preview(host: "192.0.3.25", port: 443, transport: "tcp", settings: routing).hasPrefix("PROXY"))
        routing.rules = [.init(kind: .geoip, value: "RU", target: .block)]
        precondition(try! OrbitRoutePreview.preview(host: "192.0.2.25", port: 443, transport: "tcp", settings: routing).hasPrefix("Не определено"))
        var dns = OrbitNetworkSettings(); dns.dnsMode = .doh; dns.dohFallback = .quad9
        dns.dohTimeoutMs = 3000; dns.dohCacheEnabled = false; dns.strictProtection = true
        let generated = try dns.config(["outbounds": [["protocol": "vless"]]], port: 1080)
        let dnsRoot = generated["dns"] as! [String: Any]
        let resolvers = dnsRoot["servers"] as! [[String: Any]]
        precondition(resolvers.count == 2 && dnsRoot["disableFallback"] as? Bool == false)
        precondition(dnsRoot["disableCache"] as? Bool == true)
        precondition(resolvers.allSatisfy { ($0["address"] as? String)?.hasPrefix("https://") == true && $0["tag"] as? String == "orbit-resolver" && $0["timeoutMs"] as? Int == 3000 })
        let dnsRules = (generated["routing"] as! [String: Any])["rules"] as! [[String: Any]]
        precondition(dnsRules[0]["outboundTag"] as? String == "orbit-proxy")
        precondition(!dnsRules.contains { $0["outboundTag"] as? String == "orbit-direct" })
        dns.dohFallback = .cloudflare
        do { try dns.validate(); fatalError("accepted duplicate DoH resolver") } catch {}
        dns.dohFallback = nil
        let single = try dns.config(["outbounds": [["protocol":"vless"]]], port: 1080)
        precondition((single["dns"] as! [String: Any])["disableFallback"] as? Bool == true)
        print("Universal config, network memory, adaptive MTU, DNS and route preview checks passed")
    }
}
