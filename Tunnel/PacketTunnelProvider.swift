import Foundation
import NetworkExtension
import Darwin

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let queue = DispatchQueue(label: "com.orbitvpn.tunnel.lifecycle")
    private let engine: ProxyEngine = XrayEngine()
    private var bridge: PacketBridge?
    private var generation = 0
    private var readPending = false
    private var pendingStart: ((Error?) -> Void)?
    private var activeNetwork: OrbitNetworkSettings?
    private var startedAt: Date?
    private var watchdog: DispatchSourceTimer?

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        guard let profile = options?["serverLink"] as? String,
              !profile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            completionHandler(TunnelFailure.missingProfile)
            return
        }
        let network: OrbitNetworkSettings
        do { network = try OrbitNetworkSettings.decode(options?[OrbitNetworkSettings.optionKey] as? Data) }
        catch { completionHandler(error); return }
        queue.async {
            guard self.pendingStart == nil, self.bridge == nil else {
                completionHandler(TunnelFailure.busy); return
            }
            self.generation += 1
            let session = self.generation
            self.pendingStart = completionHandler
            self.setTunnelNetworkSettings(self.networkSettings(network)) { error in
                self.queue.async {
                    guard session == self.generation, self.pendingStart != nil else { return }
                    if let error { self.finishStart(error); return }
                    do {
                        let port = try self.engine.start(profile: profile, settings: network)
                        let bridge = PacketBridgeFactory.make()
                        self.bridge = bridge
                        let flow = self.packetFlow
                        try bridge.start(port: port) { [weak flow] packet in
                            guard let flow, let first = packet.first else { return false }
                            let version = first >> 4
                            guard version == 4 || version == 6 else { return false }
                            return flow.writePackets([packet], withProtocols: [NSNumber(value: version == 6 ? AF_INET6 : AF_INET)])
                        }
                        self.activeNetwork = network
                        self.startedAt = Date()
                        self.startWatchdog()
                        self.finishStart(nil)
                        self.readPackets()
                    } catch {
                        self.stopEngine()
                        self.finishStart(error)
                    }
                }
            }
        }
    }

    private func networkSettings(_ network: OrbitNetworkSettings) -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "192.0.2.1")
        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [.default()]
        settings.ipv4Settings = ipv4
        let ipv6 = NEIPv6Settings(addresses: ["fd00::1"], networkPrefixLengths: [64])
        ipv6.includedRoutes = [.default()]
        settings.ipv6Settings = ipv6
        let dns = NEDNSSettings(servers: (try? network.tunnelDNSServers()) ?? OrbitNetworkSettings.DNS.cloudflare.addresses)
        dns.matchDomains = [""]
        settings.dnsSettings = dns
        settings.mtu = NSNumber(value: network.mtu)
        return settings
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)? = nil) {
        queue.async {
            guard messageData == OrbitTunnelStatus.request, let network = self.activeNetwork else {
                completionHandler?(nil); return
            }
            let status = OrbitTunnelStatus(version: self.engine.version(), bridge: "Outline",
                bridgeConnected: self.bridge?.isConnected == true, engineRunning: self.engine.running(),
                dnsMode: network.effectiveDNSMode.rawValue, quietLogs: network.effectiveQuietLogs,
                hasDirectRules: network.rules.contains { $0.enabled && $0.target == .direct },
                mtu: network.mtu, sampledAt: Date(), startedAt: self.startedAt)
            completionHandler?(try? JSONEncoder().encode(status))
        }
    }

    private func startWatchdog() {
        watchdog?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .seconds(10), repeating: .seconds(10), leeway: .seconds(2))
        timer.setEventHandler { [weak self] in
            guard let self, self.bridge != nil else { return }
            if self.bridge?.isConnected != true || !self.engine.running() {
                self.failTunnel(TunnelFailure.bridgeDisconnected)
            }
        }
        watchdog = timer
        timer.resume()
    }

    private func finishStart(_ error: Error?) {
        let callback = pendingStart
        pendingStart = nil
        callback?(error)
    }

    private func readPackets() {
        guard bridge != nil, !readPending else { return }
        guard bridge?.isConnected == true else {
            failTunnel(TunnelFailure.bridgeDisconnected); return
        }
        readPending = true
        let session = generation
        packetFlow.readPackets { [weak self] packets, _ in
            guard let self else { return }
            self.queue.async {
                self.readPending = false
                guard session == self.generation else { self.readPackets(); return }
                guard let bridge = self.bridge else { return }
                do {
                    for packet in packets { try bridge.write(packet) }
                    self.readPackets()
                } catch { self.failTunnel(TunnelFailure.packetWrite) }
            }
        }
    }

    private func failTunnel(_ error: Error) {
        generation += 1
        stopEngine()
        cancelTunnelWithError(error)
    }

    private func stopEngine() {
        watchdog?.cancel()
        watchdog = nil
        activeNetwork = nil
        startedAt = nil
        bridge?.stop()
        bridge = nil
        try? engine.stop()
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        queue.async {
            self.generation += 1
            self.stopEngine()
            self.finishStart(TunnelFailure.cancelled)
            completionHandler()
        }
    }
}
