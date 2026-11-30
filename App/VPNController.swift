import Foundation
import NetworkExtension
import Combine

@MainActor final class VPNController: ObservableObject {
    @Published var status: NEVPNStatus = .invalid
    @Published var errorMessage = ""
    @Published var engineInfo: [String: String] = [:]
    @Published var runtimeStats: [String: Any] = [:]
    private var desiredLink: String?
    private var retryTask: Task<Void, Never>?
    private var retryCount = 0
    private var manualOperation = false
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
            Task { @MainActor in self?.statusChanged() }
        }
    }
    func toggle(link: String) async {
        if [.connected, .connecting, .reasserting].contains(status) { desiredLink = nil; retryTask?.cancel(); manager?.connection.stopVPNTunnel(); return }
        retryCount = 0
        desiredLink = link
        await connect(link: link)
    }
    private func connect(link: String) async {
        guard !manualOperation else { return }
        manualOperation = true; defer { manualOperation = false }
        errorMessage = ""
        do {
            if manager == nil { try await load() }
            guard let manager = manager else { return }
            if [.connected, .connecting, .reasserting, .disconnecting].contains(manager.connection.status) { return }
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
            let defaults = UserDefaults.standard
            var opts: [String: NSObject] = ["serverLink": link as NSString, "engine": (defaults.string(forKey: "orbit.engine") ?? "auto") as NSString, "routing": (defaults.string(forKey: "orbit.routing") ?? "smart") as NSString]
            for (key, initial) in [("fallback", true), ("localNetwork", true), ("grpcMulti", false), ("startupProbe", false)] {
                opts[key] = NSNumber(value: defaults.object(forKey: "orbit." + key) as? Bool ?? initial)
            }
            for (key, initial) in [("directDomains", ""), ("proxyDomains", ""), ("fingerprint", "profile")] {
                opts[key] = (defaults.string(forKey: "orbit." + key) ?? initial) as NSString
            }
            if defaults.bool(forKey: "orbit.customEnabled") { opts["customJSON"] = try OrbitConfigVault.read() as NSString }
            guard desiredLink == link, !Task.isCancelled else { return }
            try session.startTunnel(options: opts)
            status = session.status
        } catch { errorMessage = "Не удалось выполнить операцию VPN (\((error as NSError).code))"; desiredLink = nil }
    }
    private func statusChanged() {
        let old = status
        status = manager?.connection.status ?? .invalid
        if status == .connected { retryCount = 0; retryTask?.cancel(); retryTask = nil; Task { await refreshRuntime() }; return }
        guard status == .disconnected, [.connected, .connecting, .reasserting, .disconnecting].contains(old),
              let link = desiredLink, !manualOperation, retryCount < 3,
              UserDefaults.standard.bool(forKey: "orbit.autoReconnect") else { return }
        retryCount += 1
        let delay = UInt64(1 << retryCount) * 1_000_000_000
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled, let self, self.desiredLink == link, self.status == .disconnected else { return }
            await self.connect(link: link)
        }
    }
    func switchServer(to link: String) async {
        guard [.connected, .connecting, .reasserting].contains(status) else { return }
        desiredLink = nil; retryTask?.cancel()
        manager?.connection.stopVPNTunnel()
        for _ in 0..<40 {
            if manager?.connection.status == .disconnected { break }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        guard manager?.connection.status == .disconnected, !Task.isCancelled else { errorMessage = "Не удалось переключить сервер"; return }
        desiredLink = link; retryCount = 0
        await connect(link: link)
    }
    private func request(_ command: String) async -> Data? {
        guard status == .connected, let session = manager?.connection as? NETunnelProviderSession else { return nil }
        return await withCheckedContinuation { continuation in
            do { try session.sendProviderMessage(Data(command.utf8)) { response in continuation.resume(returning: response) } }
            catch { continuation.resume(returning: nil) }
        }
    }
    func refreshRuntime() async {
        if let data = await request("orbit-state"), let result = try? JSONSerialization.jsonObject(with: data) as? [String: String] { engineInfo = result }
        else { engineInfo = [:] }
        if engineInfo["engine"] == "Ferrum", let data = await request("stats"), let result = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { runtimeStats = result }
        else { runtimeStats = [:] }
    }
    var label: String {
        switch status { case .connected: return "CONNECTED"; case .connecting, .reasserting: return "CONNECTING"; case .disconnecting: return "DISCONNECTING"; default: return "OFFLINE" }
    }
}
