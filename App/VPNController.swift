import Foundation
import NetworkExtension
import Combine

@MainActor final class VPNController: ObservableObject {
    @Published var status: NEVPNStatus = .invalid
    @Published var errorMessage = ""
    private var manager: NETunnelProviderManager?
    private var observer: NSObjectProtocol?
    func load() async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let providerID = (Bundle.main.bundleIdentifier ?? "com.orbitvpn.client") + ".tunnel"
        manager = managers.first { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == providerID } ?? NETunnelProviderManager()
        status = manager?.connection.status ?? .invalid
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
        observer = NotificationCenter.default.addObserver(forName: .NEVPNStatusDidChange, object: manager?.connection, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.status = self?.manager?.connection.status ?? .invalid }
        }
    }
    func toggle(link: String) async {
        errorMessage = ""
        do {
            if manager == nil { try await load() }
            guard let manager = manager else { return }
            if [.connected, .connecting, .reasserting].contains(manager.connection.status) { manager.connection.stopVPNTunnel(); return }
            guard link.hasPrefix("vless://") || link.hasPrefix("vmess://") else { errorMessage = "Import a VLESS or VMess link first"; return }
            let config = NETunnelProviderProtocol()
            config.providerBundleIdentifier = (Bundle.main.bundleIdentifier ?? "com.orbitvpn.client") + ".tunnel"
            config.serverAddress = "ORBIT"
            manager.protocolConfiguration = config
            manager.localizedDescription = "ORBIT VPN"
            manager.isEnabled = true
            try await manager.saveToPreferences()
            try await manager.loadFromPreferences()
            guard let session = manager.connection as? NETunnelProviderSession else { throw NSError(domain: "ORBIT", code: 3) }
            try session.startTunnel(options: ["serverLink": link as NSString])
            status = session.status
        } catch { errorMessage = error.localizedDescription }
    }
    var label: String {
        switch status { case .connected: return "CONNECTED"; case .connecting, .reasserting: return "CONNECTING"; case .disconnecting: return "DISCONNECTING"; default: return "OFFLINE" }
    }
}
