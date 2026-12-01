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
    private var echoChecking = false
    private var echoRequest = UUID()
    private var lastEcho = Date.distantPast
    private var lastTelemetryRequest = Date.distantPast
    private var lastRebind = Date.distantPast
    private var rebinding = false
    private var nilReplies = 0
    private var toggling = false
    private var manager: NETunnelProviderManager?
    private var observer: NSObjectProtocol?
    private var cachedProviderID: String?
    private var sharedTelemetry: OrbitSharedTelemetry?
    private var compatibleGroup: String?
    @Published private(set) var signingReport = "Не проверено"
    @Published private(set) var managerReport = "Не проверено"
    @Published private(set) var echoDetail = "Не проверено"
    @Published private(set) var resetMessage = ""
    @Published private(set) var inspecting = false
    @Published private(set) var resetting = false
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
    private func providerBundle() -> Bundle? {
        guard let directory = Bundle.main.builtInPlugInsURL, let provider = try? providerIdentifier() else { return nil }
        return ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []).compactMap { Bundle(url:$0) }.first { $0.bundleIdentifier == provider }
    }
    func inspectInstallation() async {
        guard !inspecting else { return }
        inspecting = true; defer { inspecting = false }
        let app = Bundle.main
        let ext = providerBundle()
        let appID = app.bundleIdentifier ?? "unknown"
        let extID = ext?.bundleIdentifier ?? "unknown"
        let aURL = app.executableURL, eURL = ext?.executableURL
        let group = OrbitSharedTelemetry.groupName(appID:appID)
        let result = await Task.detached(priority:.utility) { () -> (String, Bool) in
            let a = OrbitSigningAudit.read(executable:aURL), e = OrbitSigningAudit.read(executable:eURL)
            let teams = a.teamID.flatMap { first in e.teamID.map { first == $0 } }
            let prefix = a.applicationID.flatMap { first in e.applicationID.map { first.split(separator:".",maxSplits:1).first == $0.split(separator:".",maxSplits:1).first } }
            let eligible = a.groups.contains(group) && e.groups.contains(group)
            let report = "App " + a.summary(bundle:appID) + "\nExtension " + e.summary(bundle:extID)
                + "\nTeam match: " + (teams.map { $0 ? "yes" : "no" } ?? "unknown")
                + "; AppID prefix match: " + (prefix.map { $0 ? "yes" : "no" } ?? "unknown")
            return (report,eligible)
        }.value
        let appBuild = app.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "unknown"
        let extBuild = ext?.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "unknown"
        let principal = (ext?.infoDictionary?["NSExtension"] as? [String:Any])?["NSExtensionPrincipalClass"] as? String ?? "unknown"
        compatibleGroup = result.1 && FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:group) != nil ? group : nil
        signingReport = "Bundle: " + appID + " / " + extID + "\nBuild: " + appBuild + " / " + extBuild + "\nPrincipal: " + principal + "\n" + result.0 + "\nApp Group fallback: " + (compatibleGroup == nil ? "unavailable" : "available")
        if let group = compatibleGroup, UserDefaults.standard.string(forKey:OrbitSharedTelemetry.groupKey) == group,
           let raw = UserDefaults.standard.string(forKey:OrbitSharedTelemetry.sessionKey), let session = UUID(uuidString:raw) {
            sharedTelemetry = OrbitSharedTelemetry.open(group:group,session:session)
        }
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            let matching = managers.filter { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == extID }
            managerReport = "Совпадающих ORBIT: " + String(matching.count) + "; states: " + matching.map { String($0.connection.status.rawValue) }.joined(separator:",") + "; active provider match: " + (((manager?.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == extID) ? "yes" : "no")
        } catch { managerReport = "load managers: " + String((error as NSError).code) }
    }
    func resetOwnConfiguration() async {
        guard !toggling, !rebinding, !resetting, !geoUpdating, [.invalid,.disconnected].contains(status) else { resetMessage = "Сначала отключите ORBIT."; return }
        resetting = true; defer { resetting = false }
        do {
            let id = try providerIdentifier()
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            let own = managers.filter { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == id }
            guard own.allSatisfy({ [.invalid,.disconnected].contains($0.connection.status) }) else { resetMessage = "Есть активная конфигурация ORBIT."; return }
            for item in own { try await item.removeFromPreferences() }
            manager = NETunnelProviderManager(); status = .invalid; systemStrictConfigured = nil
            invalidateTelemetry(); observeConnection()
            sharedTelemetry?.clear(); sharedTelemetry = nil
            UserDefaults.standard.removeObject(forKey:OrbitSharedTelemetry.groupKey)
            UserDefaults.standard.removeObject(forKey:OrbitSharedTelemetry.sessionKey)
            resetMessage = "Удалены только настройки VPN ORBIT: " + String(own.count) + ". Подключитесь снова."
            await inspectInstallation()
        } catch { resetMessage = "Сброс не завершён: " + String((error as NSError).code) }
    }
    func load() async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let providerID = try providerIdentifier()
        manager = preferredManager(managers, providerID: providerID) ?? NETunnelProviderManager()
        status = manager?.connection.status ?? .invalid
        systemStrictConfigured = (manager?.protocolConfiguration as? NETunnelProviderProtocol)?.includeAllNetworks
        observeConnection()
        await inspectInstallation()
    }
    private func preferredManager(_ managers: [NETunnelProviderManager], providerID: String) -> NETunnelProviderManager? {
        let matching = managers.filter { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == providerID }
        if let active = matching.first(where: { $0.connection.status == .connected || $0.connection.status == .reasserting }) { return active }
        if let starting = matching.first(where: { $0.connection.status == .connecting }) { return starting }
        return matching.first(where: { $0.isEnabled }) ?? matching.first
    }
    private func invalidateTelemetry() {
        telemetryRequest = UUID(); helloRequest = UUID(); helloChecking = false
        echoRequest = UUID(); echoChecking = false; lastEcho = .distantPast; echoDetail = "Не проверено"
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
        guard !toggling, !resetting else { return }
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
            sharedTelemetry?.clear(); sharedTelemetry = nil
            UserDefaults.standard.removeObject(forKey:OrbitSharedTelemetry.groupKey)
            UserDefaults.standard.removeObject(forKey:OrbitSharedTelemetry.sessionKey)
            if let group = compatibleGroup {
                let token = UUID()
                if let file = OrbitSharedTelemetry.open(group:group,session:token) {
                    sharedTelemetry = file
                    options[OrbitSharedTelemetry.groupOption] = group as NSString
                    options[OrbitSharedTelemetry.sessionOption] = token.uuidString as NSString
                    UserDefaults.standard.set(group,forKey:OrbitSharedTelemetry.groupKey)
                    UserDefaults.standard.set(token.uuidString,forKey:OrbitSharedTelemetry.sessionKey)
                }
            }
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
        guard !rebinding, !resetting, !helloChecking, !echoChecking else { return }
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
                        if self.useSharedTelemetry() { return }
                        self.telemetryFailure("IPC: пустой ответ", detail: "snapshot: nil")
                        self.nilReplies += 1
                        self.probeIPC()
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
            if useSharedTelemetry() { return }
            telemetryFailure("Не удалось отправить запрос расширению", detail: "sendProviderMessage: " + e.domain + " / " + String(e.code))
            rebindActiveManager()
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard let self, self.telemetryRequest == id, self.checkingStatus else { return }
            self.checkingStatus = false; self.dashboardChecking = false
            if self.useSharedTelemetry() { return }
            self.telemetryFailure("Расширение не ответило за 8 секунд", detail: "snapshot timeout")
            self.nilReplies += 1
            self.probeIPC()
        }
    }
    private func useSharedTelemetry() -> Bool {
        guard [.connected,.reasserting].contains(status), let provider = try? providerIdentifier(),
              let build = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String,
              let reply = sharedTelemetry?.read(build:build,provider:provider), let info = reply.status, let dashboard = reply.dashboard else { return false }
        tunnelStatus = info; dashboardTelemetry = dashboard
        telemetryError = ""; statusTelemetryError = ""; ipcDetail = "App Group · IPC snapshot unavailable · Build " + build
        return true
    }
    private func binaryEcho() {
        guard !echoChecking, Date().timeIntervalSince(lastEcho) >= 10,
              let session = manager?.connection as? NETunnelProviderSession, [.connected,.reasserting].contains(session.status) else {
            if nilReplies >= 2 { rebindActiveManager() }; return
        }
        let token = UUID(); echoRequest = token; echoChecking = true; lastEcho = Date()
        echoDetail = "ECHO: запрос…"
        do { try session.sendProviderMessage(OrbitTelemetryEnvelope.echo) { [weak self] data in
            Task { @MainActor in
                guard let self, self.echoChecking, self.echoRequest == token else { return }
                self.echoChecking = false
                self.echoDetail = data == OrbitTelemetryEnvelope.echoResponse ? "ECHO: ответ получен" : data == nil ? "ECHO: nil" : "ECHO: другой ответ"
                if self.nilReplies >= 2 { self.rebindActiveManager() }
            }
        } } catch { echoChecking = false; echoDetail = "ECHO send: " + String((error as NSError).code); if nilReplies >= 2 { rebindActiveManager() } }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds:5_000_000_000)
            guard let self, self.echoChecking, self.echoRequest == token else { return }
            self.echoChecking = false; self.echoDetail = "ECHO: timeout"
            if self.nilReplies >= 2 { self.rebindActiveManager() }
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
                    self.binaryEcho()
                }
            }
        } catch {
            helloChecking = false
            let e = error as NSError
            ipcDetail = "HELLO: " + e.domain + " / " + String(e.code)
            binaryEcho()
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self, self.helloRequest == id, self.helloChecking else { return }
            self.helloChecking = false; self.ipcDetail = "HELLO: тайм-аут"
            self.binaryEcho()
        }
    }
    private func rebindActiveManager() {
        guard !rebinding, !toggling, !resetting, !helloChecking, !echoChecking, Date().timeIntervalSince(lastRebind) >= 20 else { return }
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
