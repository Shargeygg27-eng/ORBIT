import Foundation
import NetworkExtension
import Combine

@MainActor final class VPNController: ObservableObject {
    @Published var status: NEVPNStatus = .invalid
    @Published var errorMessage = ""
    @Published private(set) var tunnelStatus: OrbitTunnelStatus?
    @Published private(set) var checkingStatus = false
    @Published private(set) var systemStrictConfigured: Bool?
    private var statusRequest = UUID()
    private var toggling = false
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
        systemStrictConfigured = (manager?.protocolConfiguration as? NETunnelProviderProtocol)?.includeAllNetworks
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
        observer = NotificationCenter.default.addObserver(forName: .NEVPNStatusDidChange, object: manager?.connection, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.status = self?.manager?.connection.status ?? .invalid }
        }
    }
    func toggle(link: String, plan: OrbitFailoverPlan? = nil, profileID: UUID? = nil) async {
        guard !toggling else { return }
        toggling = true; defer { toggling = false }
        errorMessage = ""
        do {
            if manager == nil { try await load() }
            guard let manager = manager else { return }
            if [.connected, .connecting, .reasserting].contains(manager.connection.status) { manager.connection.stopVPNTunnel(); return }
            guard !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { errorMessage = "Import a server profile first"; return }
            let network = try OrbitNetworkSettings.loadValidated()
            let encodedNetwork = try network.encoded()
            let config = NETunnelProviderProtocol()
            config.providerBundleIdentifier = try providerIdentifier()
            config.serverAddress = "ORBIT"
            config.includeAllNetworks = network.effectiveStrictProtection
            config.enforceRoutes = false
            if network.effectiveStrictProtection {
                config.excludeLocalNetworks = false
                config.excludeAPNs = false
                config.excludeCellularServices = false
            }
            manager.protocolConfiguration = config
            manager.localizedDescription = "ORBIT VPN"
            manager.isEnabled = true
            try await manager.saveToPreferences()
            try await manager.loadFromPreferences()
            guard let session = manager.connection as? NETunnelProviderSession else { throw NSError(domain: "ORBIT", code: 3) }
            guard let persisted = manager.protocolConfiguration as? NETunnelProviderProtocol,
                  persisted.includeAllNetworks == network.effectiveStrictProtection,
                  !network.effectiveStrictProtection || (!persisted.excludeLocalNetworks && !persisted.excludeAPNs && !persisted.excludeCellularServices) else {
                throw NSError(domain: "ORBIT", code: 5, userInfo: [NSLocalizedDescriptionKey: "iOS не сохранила требуемый режим защиты. Подключение отменено."])
            }
            systemStrictConfigured = persisted.includeAllNetworks
            var options: [String: NSObject] = ["serverLink": link as NSString, OrbitNetworkSettings.optionKey: encodedNetwork as NSData]
            if let profileID { options["orbitProfileID"] = profileID.uuidString as NSString }
            if let plan { options[OrbitFailoverPlan.optionKey] = try JSONEncoder().encode(plan.validated(primary: link)) as NSData }
            try session.startTunnel(options: options)
            status = session.status
        } catch { errorMessage = error.localizedDescription }
    }
    func refreshTunnelStatus() {
        let requestID = UUID()
        statusRequest = requestID
        tunnelStatus = nil
        guard let session = manager?.connection as? NETunnelProviderSession, [.connected, .reasserting].contains(session.status) else {
            checkingStatus = false; return
        }
        checkingStatus = true
        do {
            try session.sendProviderMessage(OrbitTunnelStatus.request) { [weak self] data in
                Task { @MainActor in
                    guard let self, self.statusRequest == requestID, self.checkingStatus else { return }
                    self.checkingStatus = false
                    guard let current = self.manager?.connection.status, [.connected, .reasserting].contains(current), let data else { return }
                    self.tunnelStatus = try? JSONDecoder().decode(OrbitTunnelStatus.self, from: data)
                }
            }
        } catch { checkingStatus = false }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self, self.statusRequest == requestID, self.checkingStatus else { return }
            self.checkingStatus = false
        }
    }
    var label: String {
        switch status { case .connected: return "CONNECTED"; case .connecting, .reasserting: return "CONNECTING"; case .disconnecting: return "DISCONNECTING"; default: return "OFFLINE" }
    }
}
