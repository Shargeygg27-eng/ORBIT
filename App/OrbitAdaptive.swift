import Foundation
import Combine
import NetworkExtension
import Network

/// Direct TCP endpoint probes in the app process, only while ORBIT is disconnected.
@MainActor final class OrbitAdaptive: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var completed = 0
    @Published private(set) var total = 0
    @Published private(set) var message = ""
    @Published private(set) var networkKind: String?
    private let monitor = NWPathMonitor()
    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let kind: String? = path.status != .satisfied ? nil :
                path.usesInterfaceType(.wifi) ? "wifi" :
                path.usesInterfaceType(.cellular) ? "cellular" :
                path.usesInterfaceType(.wiredEthernet) ? "wired" : "other"
            Task { @MainActor in
                guard let self else { return }
                if self.networkKind != kind { self.cancel() }
                self.networkKind = kind
            }
        }
        monitor.start(queue: DispatchQueue(label: "orbit.adaptive.path"))
    }
    deinit { monitor.cancel() }
    private var scanTask: Task<Void, Never>?

    func scan(store: ServerStore, vpn: VPNController) {
        guard !busy, store.vaultAvailable, [.invalid, .disconnected].contains(vpn.status) else { return }
        guard let network = networkKind else { message = "Сеть недоступна или ещё не определена."; return }
        let transport = OrbitNetworkSettings.load().effectiveTransport
        let profiles = Array(store.servers.prefix(100))
        guard !profiles.isEmpty else { message = "Добавьте серверы."; return }
        busy = true; completed = 0; total = profiles.count; message = ""
        scanTask = Task { [weak self] in
            guard let self else { return }
            defer { self.busy = false; self.scanTask = nil }
            for profile in profiles {
                guard !Task.isCancelled, [.invalid, .disconnected].contains(vpn.status) else {
                    self.message = "Проверка остановлена."; return
                }
                let endpoint = OrbitTCPProbe.endpoint(profile.link)
                let delay: Int?
                if let endpoint { delay = await OrbitTCPProbe.measure(endpoint) } else { delay = nil }
                guard !Task.isCancelled, [.invalid, .disconnected].contains(vpn.status) else {
                    self.message = "Проверка остановлена."; return
                }
                do { try store.recordProbe(id: profile.id, testedLink: profile.link, delay: delay, network: network, transportRevision: transport.revision, method: "tcp", unsupported: endpoint == nil) }
                catch { self.message = "Не удалось сохранить результат."; return }
                self.completed += 1
            }
            self.message = profiles.count < store.servers.count ? "Проверены первые 100 профилей." : "Проверка завершена."
        }
    }

    func cancel() { scanTask?.cancel() }
}
