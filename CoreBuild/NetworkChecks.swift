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
        print("Orbit network settings checks passed")
    }
}
