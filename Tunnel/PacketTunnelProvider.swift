import Foundation
import NetworkExtension
import OrbitCore
import Darwin

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let xray = XrayV3API()
    private var tunBridge: Tun2socksTunnel?
    private var outlineClient: OutlineClient?
    private var packetWriter: OrbitTunWriter?

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        guard let link = options?["serverLink"] as? String,
              !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            completionHandler(NSError(domain: "ORBIT", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing server configuration"]))
            return
        }

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "192.0.2.1")
        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [.default()]
        settings.ipv4Settings = ipv4
        let ipv6 = NEIPv6Settings(addresses: ["fd00::1"], networkPrefixLengths: [64])
        ipv6.includedRoutes = [.default()]
        settings.ipv6Settings = ipv6
        let dns = NEDNSSettings(servers: ["1.1.1.1", "2606:4700:4700::1111"])
        dns.matchDomains = [""]
        settings.dnsSettings = dns
        settings.mtu = 1400

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else {
                completionHandler(NSError(domain: "ORBIT", code: 2))
                return
            }
            if let error { completionHandler(error); return }
            Task {
                do {
                    try self.startXrayAndBridge(shareText: link)
                    completionHandler(nil)
                    self.readPackets()
                } catch {
                    self.stopEngine()
                    completionHandler(error)
                }
            }
        }
    }

    private func startXrayAndBridge(shareText: String) throws {
        // libXray parses VLESS/VMess/Trojan/SS and supported Xray share formats.
        let converted = try xray.convertShareLinks(shareText)
        guard let data = converted.data(using: .utf8),
              var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "ORBIT", code: 10, userInfo: [NSLocalizedDescriptionKey: "Invalid converted Xray configuration"])
        }

        let port = try xray.freePort()
        let inbound: [String: Any] = [
            "tag": "orbit-socks-in",
            "listen": "127.0.0.1",
            "port": port,
            "protocol": "socks",
            "settings": ["auth": "noauth", "udp": true, "userLevel": 0]
        ]
        root["inbounds"] = [inbound]
        if root["log"] == nil { root["log"] = ["loglevel": "warning"] }
        let finalData = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        guard let finalJSON = String(data: finalData, encoding: .utf8) else {
            throw NSError(domain: "ORBIT", code: 11, userInfo: [NSLocalizedDescriptionKey: "Could not serialize Xray configuration"])
        }

        try xray.validate(json: finalJSON)
        try xray.start(json: finalJSON)

        let clientResult = OutlineNewClient("endpoint: 127.0.0.1:\(port)")
        if let error = clientResult?.error {
            try? xray.stop()
            throw NSError(domain: "ORBIT", code: 12, userInfo: [NSLocalizedDescriptionKey: error.message])
        }
        guard let client = clientResult?.client else {
            try? xray.stop()
            throw NSError(domain: "ORBIT", code: 13, userInfo: [NSLocalizedDescriptionKey: "Outline SOCKS client was not created"])
        }

        let writer = OrbitTunWriter(packetFlow: packetFlow)
        let result = Tun2socksConnectOutlineTunnel(writer, client, true)
        if let error = result?.error {
            try? xray.stop()
            throw NSError(domain: "ORBIT", code: 14, userInfo: [NSLocalizedDescriptionKey: error.message])
        }
        guard let tunnel = result?.tunnel else {
            try? xray.stop()
            throw NSError(domain: "ORBIT", code: 15, userInfo: [NSLocalizedDescriptionKey: "tun2socks bridge was not created"])
        }
        packetWriter = writer
        outlineClient = client
        tunBridge = tunnel
    }

    private func readPackets() {
        guard tunBridge?.isConnected() == true else { return }
        packetFlow.readPackets { [weak self] packets, _ in
            guard let self, let bridge = self.tunBridge else { return }
            for packet in packets {
                var written = 0
                do { try bridge.write(packet, ret0_: &written) }
                catch { self.cancelTunnelWithError(error); return }
            }
            self.readPackets()
        }
    }

    private func stopEngine() {
        tunBridge?.disconnect()
        tunBridge = nil
        outlineClient = nil
        packetWriter = nil
        try? xray.stop()
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        stopEngine()
        completionHandler()
    }
}

private final class OrbitTunWriter: NSObject, Tun2socksTunWriterProtocol {
    weak var packetFlow: NEPacketTunnelFlow?
    init(packetFlow: NEPacketTunnelFlow) { self.packetFlow = packetFlow }

    func close() throws {}

    func write(_ p0: Data?, n: UnsafeMutablePointer<Int>?) throws {
        guard let packet = p0, !packet.isEmpty else { return }
        let version = packet.first.map { $0 >> 4 } ?? 4
        let proto = version == 6 ? AF_INET6 : AF_INET
        let success = packetFlow?.writePackets([packet], withProtocols: [NSNumber(value: proto)]) ?? false
        if !success {
            throw NSError(domain: "ORBIT", code: 16, userInfo: [NSLocalizedDescriptionKey: "Failed to write packet to Network Extension"])
        }
        n?.pointee = packet.count
    }
}
