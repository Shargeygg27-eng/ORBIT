import Foundation
import NetworkExtension
import Combine

@MainActor final class VPNController: ObservableObject {
    @Published var status: NEVPNStatus = .invalid
    @Published var errorMessage = ""
    private var manager: NETunnelProviderManager?
    private var observer: NSObjectProtocol?
    private func providerIdentifier() throws -> String {
        let directory = Bundle.main.builtInPlugInsURL
        let urls = directory.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        let providers = urls.filter { $0.pathExtension == "appex" }.compactMap { Bundle(url: $0) }.filter {
            let ext = $0.infoDictionary?["NSExtension"] as? [String: Any]
            return ext?["NSExtensionPointIdentifier"] as? String == "com.apple.networkextension.packet-tunnel"
        }
        guard providers.count == 1, let identifier = providers.first?.bundleIdentifier else {
            throw NSError(domain: "ORBIT", code: 4, userInfo: [NSLocalizedDescriptionKey: "Packet Tunnel extension missing or ambiguous"])
        }
        return identifier
    }
    func load() async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let providerID = try providerIdentifier()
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
            guard OrbitSettings.supportedLink(link) else { errorMessage = "Добавьте поддерживаемую подписку"; return }
            let config = NETunnelProviderProtocol()
            config.providerBundleIdentifier = try providerIdentifier()
            config.serverAddress = "ORBIT"
            manager.protocolConfiguration = config
            manager.localizedDescription = "ORBIT VPN"
            manager.isEnabled = true
            try await manager.saveToPreferences()
            try await manager.loadFromPreferences()
            guard let session = manager.connection as? NETunnelProviderSession else { throw NSError(domain: "ORBIT", code: 3) }
            try session.startTunnel(options: ["serverLink": link as NSString, "engine": (UserDefaults.standard.string(forKey: "orbit.engine") ?? "auto") as NSString, "routing": (UserDefaults.standard.string(forKey: "orbit.routing") ?? "smart") as NSString, "fallback": NSNumber(value: UserDefaults.standard.object(forKey: "orbit.fallback") as? Bool ?? true)])
            status = session.status
        } catch { errorMessage = "Не удалось выполнить операцию VPN (\((error as NSError).code))" }
    }
    var label: String {
        switch status { case .connected: return "CONNECTED"; case .connecting, .reasserting: return "CONNECTING"; case .disconnecting: return "DISCONNECTING"; default: return "OFFLINE" }
    }
}
