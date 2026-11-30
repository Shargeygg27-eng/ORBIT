import Foundation
import NetworkExtension
import Combine

@MainActor final class VPNController: ObservableObject {
    @Published var status: NEVPNStatus = .invalid
    @Published var errorMessage = ""
    @Published private(set) var tunnelStatus: OrbitTunnelStatus?
    @Published private(set) var checkingStatus = false
    @Published private(set) var systemStrictConfigured: Bool?
    @Published private(set) var geoUpdating = false
    @Published private(set) var geoMessage = ""
    @Published private(set) var dashboardTelemetry: OrbitDashboardTelemetry?
    @Published private(set) var dashboardChecking = false
    @Published private(set) var telemetryError = ""
    @Published private(set) var statusTelemetryError = ""
    private var dashboardRequest = UUID()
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
        observeConnection()
    }
    private func observeConnection() {
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
        observer = NotificationCenter.default.addObserver(forName: .NEVPNStatusDidChange, object: manager?.connection, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.status = self?.manager?.connection.status ?? .invalid
                self?.checkGeoSchedule()
                if let self, ![.connected, .reasserting].contains(self.status) {
                    self.statusRequest = UUID(); self.checkingStatus = false; self.tunnelStatus = nil; self.statusTelemetryError = ""
                    self.dashboardRequest = UUID(); self.dashboardChecking = false; self.dashboardTelemetry = nil; self.telemetryError = ""
                }
            }
        }
    }
    func toggle(link: String, plan: OrbitFailoverPlan? = nil, profileID: UUID? = nil, networkKind: String? = nil) async {
        guard !toggling else { return }
        toggling = true; defer { toggling = false }
        errorMessage = ""
        do {
            if manager == nil { try await load() }
            guard let manager = manager else { return }
            if [.connected, .connecting, .reasserting].contains(manager.connection.status) { manager.connection.stopVPNTunnel(); return }
            guard !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { errorMessage = "Import a server profile first"; return }
            let saved = try OrbitNetworkSettings.loadValidated()
            let network = saved.resolvedForNetwork(networkKind)
            do { try OrbitConfigEngine.validateSelection(link, settings: network) }
            catch { errorMessage = "Профиль несовместим с выбранным ядром или сетевыми параметрами."; return }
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
            observeConnection()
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
        } catch { errorMessage = "Не удалось выполнить операцию VPN (код \((error as NSError).code))" }
    }
    func checkGeoSchedule() {
        guard status == .connected, !geoUpdating, UserDefaults.standard.bool(forKey: "orbit.geo.auto") else { return }
        let last = UserDefaults.standard.double(forKey: "orbit.geo.last")
        guard Date().timeIntervalSince1970 - last >= 86400 else { return }
        Task { await updateGeodata() }
    }
    func updateGeodata() async {
        guard status == .connected, !geoUpdating else { return }
        geoUpdating = true; defer { geoUpdating = false }
        geoMessage = "Загрузка и проверка GeoIP / GeoSite…"
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "orbit.geo.last")
        do {
            try await OrbitGeoUpdater.perform { command in try await self.sendGeo(command) }
            geoMessage = "Базы проверены. Переподключите VPN для применения."
            refreshTunnelStatus()
        } catch { geoMessage = "Обновление не применено. Рабочие базы сохранены." }
    }
    func resetGeodata() async {
        guard status == .connected, !geoUpdating else { return }
        do { try await sendGeo(.init(kind: .reset, id: UUID())); geoMessage = "Встроенные базы будут использованы при переподключении."; refreshTunnelStatus() }
        catch { geoMessage = "Не удалось сбросить базы." }
    }
    private func sendGeo(_ command: OrbitGeoCommand) async throws {
        guard status == .connected, let session = manager?.connection as? NETunnelProviderSession else { throw OrbitGeoError.disconnected }
        let bytes = try command.encoded()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let once = OrbitGeoReply(continuation)
            do { try session.sendProviderMessage(bytes) { data in
                once.finish(data == Data([1]) ? .success(()) : .failure(OrbitGeoError.refused))
            } } catch { once.finish(.failure(error)) }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 15) { once.finish(.failure(OrbitGeoError.refused)) }
        }
    }
    func refreshTunnelStatus() {
        guard let session = manager?.connection as? NETunnelProviderSession, [.connected, .reasserting].contains(session.status) else {
            statusRequest = UUID(); checkingStatus = false; tunnelStatus = nil; return
        }
        guard !checkingStatus else { return }
        let requestID = UUID()
        statusRequest = requestID
        checkingStatus = true
        do {
            try session.sendProviderMessage(OrbitTunnelStatus.request) { [weak self] data in
                Task { @MainActor in
                    guard let self, self.statusRequest == requestID, self.checkingStatus else { return }
                    self.checkingStatus = false
                    guard let current = self.manager?.connection.status, [.connected, .reasserting].contains(current) else { self.tunnelStatus = nil; return }
                    guard let data else { self.tunnelStatus = nil; self.statusTelemetryError = "Расширение не вернуло состояние движка"; return }
                    do { self.tunnelStatus = try JSONDecoder().decode(OrbitTunnelStatus.self, from: data); self.statusTelemetryError = "" }
                    catch { self.tunnelStatus = nil; self.statusTelemetryError = "Не удалось прочитать состояние движка" }
                }
            }
        } catch { checkingStatus = false; tunnelStatus = nil; statusTelemetryError = "Не удалось запросить состояние движка" }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            guard let self, self.statusRequest == requestID, self.checkingStatus else { return }
            self.checkingStatus = false
            self.tunnelStatus = nil
            self.statusTelemetryError = "Истекло время ожидания состояния движка"
        }
    }
    func refreshDashboardTelemetry() {
        guard let session = manager?.connection as? NETunnelProviderSession, [.connected, .reasserting].contains(session.status) else {
            dashboardRequest = UUID(); dashboardChecking = false; dashboardTelemetry = nil; return
        }
        guard !dashboardChecking else { return }
        let id = UUID(); dashboardRequest = id; dashboardChecking = true
        do {
            try session.sendProviderMessage(OrbitDashboardTelemetry.request) { [weak self] data in
                Task { @MainActor in
                    guard let self, self.dashboardRequest == id, self.dashboardChecking else { return }
                    self.dashboardChecking = false
                    guard let current = self.manager?.connection.status, [.connected, .reasserting].contains(current) else { return }
                    guard let data else { self.dashboardTelemetry = nil; self.telemetryError = "Расширение вернуло пустой ответ"; return }
                    do { self.dashboardTelemetry = try JSONDecoder().decode(OrbitDashboardTelemetry.self, from: data); self.telemetryError = "" }
                    catch { self.dashboardTelemetry = nil; self.telemetryError = "Несовместимый формат телеметрии" }
                }
            }
        } catch { dashboardChecking = false; dashboardTelemetry = nil; telemetryError = "Не удалось отправить запрос расширению" }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard let self, self.dashboardRequest == id, self.dashboardChecking else { return }
            self.dashboardChecking = false
            self.dashboardTelemetry = nil
            self.telemetryError = "Расширение не ответило за 8 секунд"
        }
    }
    var label: String {
        switch status { case .connected: return "CONNECTED"; case .connecting, .reasserting: return "CONNECTING"; case .disconnecting: return "DISCONNECTING"; default: return "OFFLINE" }
    }
}

private final class OrbitGeoReply: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    init(_ value: CheckedContinuation<Void, Error>) { continuation = value }
    func finish(_ result: Result<Void, Error>) {
        lock.lock(); let value = continuation; continuation = nil; lock.unlock()
        value?.resume(with: result)
    }
}
