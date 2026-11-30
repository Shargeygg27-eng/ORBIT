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
        print("Universal config and network memory checks passed")
    }
}
