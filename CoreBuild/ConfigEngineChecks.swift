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
        print("Universal config checks passed")
    }
}
