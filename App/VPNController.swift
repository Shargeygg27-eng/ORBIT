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
    @Published private(set) var ipcDetail = "Не проверено"
    private var telemetryRequest = UUID()
    private var helloRequest = UUID()
    private var helloChecking = false
    private var lastTelemetryRequest = Date.distantPast
    private var lastRebind = Date.distantPast
    private var rebinding = false
    private var nilReplies = 0
    private var toggling = false
    private var manager: NETunnelProviderManager?
    private var observer: NSObjectProtocol?
    private var cachedProviderID: String?
    private func providerIdentifier() throws -> String {
        if let cachedProviderID { return cachedProviderID }
        let directory = Bundle.main.builtInPlugInsURL
        let urls = directory.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        let providers = urls.filter { $0.pathExtension == "appex" }.compactMap { Bundle(url: $0) }.filter {
            let ext = $0.infoDictionary?["NSExtension"] as? [String: Any]
            return ext?["NSExtensionPointIdentifier"] as? String == "com.apple.networkextension.packet-tunnel"
        }
        guard providers.count == 1, let identifier = providers.first?.bundleIdentifier else {
            throw NSError(domain: "ORBIT", code: 4, userInfo: [NSLocalizedDescriptionKey: "Packet Tunnel extension missing or ambiguous"])
        }
        cachedProviderID = identifier
        return identifier
    }
    func load() async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let providerID = try providerIdentifier()
        manager = preferredManager(managers, providerID: providerID) ?? NETunnelProviderManager()
        status = manager?.connection.status ?? .invalid
        systemStrictConfigured = (manager?.protocolConfiguration as? NETunnelProviderProtocol)?.includeAllNetworks
        observeConnection()
    }
    private func preferredManager(_ managers: [NETunnelProviderManager], providerID: String) -> NETunnelProviderManager? {
        let matching = managers.filter { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == providerID }
        if let active = matching.first(where: { $0.connection.status == .connected || $0.connection.status == .reasserting }) { return active }
        if let starting = matching.first(where: { $0.connection.status == .connecting }) { return starting }
        return matching.first(where: { $0.isEnabled }) ?? matching.first
    }
    private func invalidateTelemetry() {
        telemetryRequest = UUID(); helloRequest = UUID(); helloChecking = false
        checkingStatus = false; dashboardChecking = false; tunnelStatus = nil; dashboardTelemetry = nil
        lastTelemetryRequest = .distantPast
    }
    private func observeConnection() {
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
        observer = NotificationCenter.default.addObserver(forName: .NEVPNStatusDidChange, object: manager?.connection, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.status = self?.manager?.connection.status ?? .invalid
                self?.checkGeoSchedule()
                if let self, ![.connected, .reasserting].contains(self.status) {
                    self.invalidateTelemetry(); self.statusTelemetryError = ""; self.telemetryError = ""
                    self.ipcDetail = "Нет активного туннеля"; self.nilReplies = 0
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
    func refreshTunnelStatus() { refreshTelemetry() }
    func refreshDashboardTelemetry() { refreshTelemetry() }
    func refreshTelemetry() {
        guard !rebinding else { return }
        guard let session = manager?.connection as? NETunnelProviderSession,
              [.connected, .reasserting].contains(session.status) else {
            invalidateTelemetry(); return
        }
        guard !checkingStatus, Date().timeIntervalSince(lastTelemetryRequest) >= 1 else { return }
        lastTelemetryRequest = Date()
        let id = UUID(); telemetryRequest = id
        checkingStatus = true; dashboardChecking = true
        do {
            try session.sendProviderMessage(OrbitTelemetryEnvelope.request) { [weak self] data in
                Task { @MainActor in
                    guard let self, self.telemetryRequest == id, self.checkingStatus else { return }
                    self.checkingStatus = false; self.dashboardChecking = false
                    guard let current = self.manager?.connection.status, [.connected, .reasserting].contains(current) else { self.invalidateTelemetry(); return }
                    guard let data else {
                        self.telemetryFailure("IPC: пустой ответ", detail: "snapshot: nil")
                        self.nilReplies += 1
                        self.probeIPC()
                        if self.nilReplies >= 2 { self.rebindActiveManager() }
                        return
                    }
                    do {
                        let reply = try JSONDecoder().decode(OrbitTelemetryEnvelope.self, from: data)
                        let provider = try self.providerIdentifier()
                        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
                        guard reply.identity.matches(build: build, provider: provider) else {
                            self.telemetryFailure("Несовместимая версия расширения", detail: "IPC identity mismatch"); return
                        }
                        self.nilReplies = 0
                        self.helloRequest = UUID(); self.helloChecking = false
                        self.ipcDetail = "IPC v2 · Build " + reply.identity.build + " · " + reply.code
                        guard reply.coherent(), let info = reply.status, let dashboard = reply.dashboard else {
                            self.telemetryFailure(reply.code == "ready" ? "Снимок устарел или не согласован" : "Расширение: " + reply.code, detail: self.ipcDetail)
                            return
                        }
                        self.tunnelStatus = info; self.dashboardTelemetry = dashboard
                        self.statusTelemetryError = ""; self.telemetryError = ""
                    } catch {
                        self.telemetryFailure("Неверный формат телеметрии", detail: "snapshot decode: " + String((error as NSError).code))
                        self.probeIPC()
                    }
                }
            }
        } catch {
            checkingStatus = false; dashboardChecking = false
            let e = error as NSError
            telemetryFailure("Не удалось отправить запрос расширению", detail: "sendProviderMessage: " + e.domain + " / " + String(e.code))
            rebindActiveManager()
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard let self, self.telemetryRequest == id, self.checkingStatus else { return }
            self.checkingStatus = false; self.dashboardChecking = false
            self.telemetryFailure("Расширение не ответило за 8 секунд", detail: "snapshot timeout")
            self.probeIPC(); self.rebindActiveManager()
        }
    }
    private func telemetryFailure(_ text: String, detail: String) {
        tunnelStatus = nil; dashboardTelemetry = nil
        statusTelemetryError = text; telemetryError = text; ipcDetail = detail
    }
    private func probeIPC() {
        guard !helloChecking, let session = manager?.connection as? NETunnelProviderSession,
              [.connected, .reasserting].contains(session.status) else { return }
        let id = UUID(); helloRequest = id; helloChecking = true
        do {
            try session.sendProviderMessage(OrbitTelemetryEnvelope.hello) { [weak self] data in
                Task { @MainActor in
                    guard let self, self.helloRequest == id, self.helloChecking else { return }
                    self.helloChecking = false
                    if let data, let reply = try? JSONDecoder().decode(OrbitIPCIdentity.self, from: data),
                       let provider = try? self.providerIdentifier() {
                        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
                        self.ipcDetail = reply.matches(build: build, provider: provider)
                            ? "HELLO: доставлено · Build " + reply.build : "HELLO: версия / идентификатор не совпадает"
                    } else { self.ipcDetail = data == nil ? "HELLO: пустой ответ iOS" : "HELLO: неизвестный формат" }
                }
            }
        } catch {
            helloChecking = false
            let e = error as NSError
            ipcDetail = "HELLO: " + e.domain + " / " + String(e.code)
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self, self.helloRequest == id, self.helloChecking else { return }
            self.helloChecking = false; self.ipcDetail = "HELLO: тайм-аут"
        }
    }
    private func rebindActiveManager() {
        guard !rebinding, !toggling, Date().timeIntervalSince(lastRebind) >= 20 else { return }
        lastRebind = Date(); rebinding = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.rebinding = false }
            do {
                let provider = try self.providerIdentifier()
                let managers = try await NETunnelProviderManager.loadAllFromPreferences()
                guard !self.toggling, let active = self.preferredManager(managers, providerID: provider),
                      [.connected, .reasserting].contains(active.connection.status) else { return }
                self.manager = active
                self.status = active.connection.status
                self.systemStrictConfigured = (active.protocolConfiguration as? NETunnelProviderProtocol)?.includeAllNetworks
                self.observeConnection()
                self.lastTelemetryRequest = .distantPast
            } catch {
                let e = error as NSError
                self.ipcDetail = "Перепривязка: " + e.domain + " / " + String(e.code)
            }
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
