import Foundation
@main struct NetworkChecks {
    static func main() throws {
        var settings = OrbitNetworkSettings()
        let source: [String: Any] = ["outbounds": [["protocol": "vless", "tag": "old"]], "inbounds": [["listen": "0.0.0.0"]]]
        let config = try settings.config(source, port: 1080)
        let inbound = (config["inbounds"] as! [[String: Any]])[0]
        precondition(inbound["listen"] as! String == "127.0.0.1")
        let out = config["outbounds"] as! [[String: Any]]
        precondition(out[0]["tag"] as! String == "orbit-proxy")
        settings.rules = [.init(kind: .domain, value: "example.org", target: .block)]
        do { try settings.validate(); fatalError("accepted domain without sniffing") } catch {}
        settings.sniffing = true
        let changed = try settings.config(source, port: 1080)
        let rules = (changed["routing"] as! [String: Any])["rules"] as! [[String: Any]]
        precondition(rules[0]["outboundTag"] as! String == "orbit-proxy")
        precondition(rules[1]["outboundTag"] as! String == "orbit-block")
        settings.dns = .custom; settings.customDNS = "bad"
        do { try settings.validate(); fatalError("accepted bad DNS") } catch {}
        settings.customDNS = "9.9.9.9, 2620:fe::fe"
        settings.rules = [.init(kind: .ip, value: "192.0.2.0/33")]
        do { try settings.validate(); fatalError("accepted bad CIDR") } catch {}
        settings.rules = [.init(kind: .port, value: "443", target: .proxy)]
        let data = try settings.encoded()
        precondition(try! OrbitNetworkSettings.decode(data) == settings)
        var secure = OrbitNetworkSettings()
        secure.dnsMode = .doh
        secure.rules = [.init(kind: .port, value: "443", target: .direct)]
        secure.domainStrategy = .ipIfNonMatch
        precondition(try! secure.tunnelDNSServers() == [OrbitNetworkSettings.virtualDNS])
        let encrypted = try secure.config(source, port: 1080)
        let dns = encrypted["dns"] as! [String: Any]
        precondition(dns["disableFallback"] as? Bool == true)
        let routes = encrypted["routing"] as! [String: Any]
        precondition(routes["domainStrategy"] as? String == "IPIfNonMatch")
        let rs = routes["rules"] as! [[String: Any]]
        precondition(rs[0]["outboundTag"] as? String == "orbit-proxy")
        precondition(rs[1]["outboundTag"] as? String == "orbit-dns")
        precondition(rs[2]["outboundTag"] as? String == "orbit-direct")
        let log = encrypted["log"] as! [String: Any]
        precondition(log["loglevel"] as? String == "none")
        secure.dns = .custom; secure.customDoH = "https+local://example.org/dns-query"
        do { try secure.validate(); fatalError("accepted local DNS") } catch {}
        secure.customDoH = "https://example.org/dns-query"
        _ = try secure.config(source, port: 1080)
        var fake = OrbitNetworkSettings()
        fake.dnsMode = .fake
        do { try fake.validate(); fatalError("accepted FakeDNS without sniffing") } catch {}
        fake.sniffing = true
        fake.rules = [.init(kind: .geosite, value: "category-ads-all", target: .block)]
        let f = try fake.config(source, port: 1080)
        precondition((f["fakedns"] as! [[String: Any]]).count == 2)
        let fDNS = f["dns"] as! [String: Any]
        precondition((fDNS["servers"] as! [[String: Any]])[0]["address"] as? String == "fakedns")
        precondition((fDNS["servers"] as! [[String: Any]])[1]["address"] as? String == "https://1.1.1.1/dns-query")
        let fRoutes = (f["routing"] as! [String: Any])["rules"] as! [[String: Any]]
        precondition(fRoutes[2]["outboundTag"] as? String == "orbit-block")
        precondition(fRoutes[3]["domain"] as? [String] == ["geosite:category-ads-all"])
        fake.rules.append(.init(kind: .port, value: "443", target: .direct))
        do { try fake.validate(); fatalError("accepted FakeDNS with DIRECT") } catch {}
        fake.rules = [.init(kind: .geoip, value: "RU")]
        do { try fake.validate(); fatalError("accepted FakeDNS with GeoIP") } catch {}
        fake.dnsMode = .doh
        let geo = try fake.config(source, port: 1080)
        let geoRoutes = (geo["routing"] as! [String: Any])["rules"] as! [[String: Any]]
        precondition(geoRoutes[2]["ip"] as? [String] == ["geoip:ru"])
        fake.rules = [.init(kind: .geosite, value: "ext:evil.dat:foo")]
        do { try fake.validate(); fatalError("accepted external geo path") } catch {}
        var strict = OrbitNetworkSettings()
        precondition(!strict.effectiveStrictProtection)
        strict.strictProtection = true
        strict.rules = [.init(kind: .port, value: "443", target: .direct)]
        do { try strict.validate(); fatalError("accepted strict protection with DIRECT") } catch {}
        strict.rules[0].enabled = false
        precondition(try! OrbitNetworkSettings.decode(strict.encoded()).effectiveStrictProtection)
        strict.rules[0].enabled = true
        strict.rules[0].target = .block
        _ = try strict.config(source, port: 1080)
        var smart = OrbitNetworkSettings()
        precondition(smart.effectiveSmartRouting)
        let smartConfig = try smart.config(source, port: 1080)
        let smartRules = (smartConfig["routing"] as! [String: Any])["rules"] as! [[String: Any]]
        precondition(smartRules.contains { ($0["domain"] as? [String])?.contains("domain:ru") == true && ($0["outboundTag"] as? String) == "orbit-direct" })
        smart.strictProtection = true
        precondition(!smart.effectiveSmartRouting)
        let strictConfig = try smart.config(source, port: 1080)
        let strictRules = (strictConfig["routing"] as! [String: Any])["rules"] as! [[String: Any]]
        precondition(!strictRules.contains { ($0["outboundTag"] as? String) == "orbit-direct" })
        smart.strictProtection = false; smart.smartRouting = false
        precondition(!smart.effectiveSmartRouting)
        var split = OrbitNetworkSettings()
        split.dnsMode = .split
        let splitConfig = try split.config(source, port: 1080)
        let splitDNS = splitConfig["dns"] as! [String: Any]
        precondition(splitDNS["disableFallbackIfMatch"] as? Bool == true)
        let resolvers = splitDNS["servers"] as! [[String: Any]]
        precondition(resolvers[0]["skipFallback"] as? Bool == true)
        precondition(resolvers[0]["tag"] as? String == "orbit-resolver-ru")
        let splitRoutes = (splitConfig["routing"] as! [String: Any])["rules"] as! [[String: Any]]
        precondition(splitRoutes[0]["outboundTag"] as? String == "orbit-dns-direct")
        precondition(splitRoutes[1]["outboundTag"] as? String == "orbit-proxy")
        split.strictProtection = true
        do { try split.validate(); fatalError("accepted split with strict") } catch {}
        split.strictProtection = false; split.engineChoice = .ferrum
        do { try split.validate(); fatalError("accepted split with Ferrum") } catch {}
        print("Orbit network settings checks passed")
    }
}
