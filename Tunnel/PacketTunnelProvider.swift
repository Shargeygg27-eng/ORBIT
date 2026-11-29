import Foundation
import NetworkExtension
import SwiftyXrayKit

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private var engine: XRayTunnel?
    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        guard let link = options?["serverLink"] as? String, link.hasPrefix("vless://") || link.hasPrefix("vmess://") else {
            completionHandler(NSError(domain: "ORBIT", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing supported server link"]))
            return
        }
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
            if let error = error { completionHandler(error); return }
            guard let self = self else { completionHandler(NSError(domain: "ORBIT", code: 2)); return }
            Task {
            do {
                let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let bridge = XRayTunnel(packetFlow: self.packetFlow)
                self.engine = bridge
                try await bridge.run(dataDir: directory, config: .url(link), finalConfigPath: directory.appendingPathComponent("config.json"))
                try? FileManager.default.removeItem(at: directory.appendingPathComponent("config.json"))
                completionHandler(nil)
            } catch {
                await self.engine?.stop(); self.engine = nil
                completionHandler(error)
            }
            }
        }
    }
    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        Task { await engine?.stop(); engine = nil; completionHandler() }
    }
}
