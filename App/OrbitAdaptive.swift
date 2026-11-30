import Foundation
import Combine
import NetworkExtension
import Network

/// Native Xray proxy probes, isolated in the app process, never inside the active VPN core.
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
    private let worker = DispatchQueue(label: "orbit.adaptive.probe", qos: .utility)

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
                let delay: Int? = await withCheckedContinuation { continuation in
                    self.worker.async {
                        let api = XrayV3API()
                        do {
                            let input = try OrbitProfile.coreInput(profile.link)
                            let json = input.hasPrefix("{") ? input : try api.convertShareLinks(input)
                            guard let root = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
                                  let outbounds = root["outbounds"] as? [[String: Any]], outbounds.count == 1 else {
                                continuation.resume(returning: nil); return
                            }
                            let effective = try transport.apply(root)
                            let data = try JSONSerialization.data(withJSONObject: ["outbounds": effective])
                            let result = try api.probe([.init(xrayJson: String(decoding: data, as: UTF8.self), outboundTag: "orbit-proxy")]).first
                            continuation.resume(returning: result.flatMap { $0.success && $0.delay >= 0 ? $0.delay : nil })
                        } catch { continuation.resume(returning: nil) }
                    }
                }
                guard !Task.isCancelled, [.invalid, .disconnected].contains(vpn.status) else {
                    self.message = "Проверка остановлена."; return
                }
                do { try store.recordProbe(id: profile.id, testedLink: profile.link, delay: delay, network: network, transportRevision: transport.revision) }
                catch { self.message = "Не удалось сохранить результат."; return }
                self.completed += 1
            }
            self.message = profiles.count < store.servers.count ? "Проверены первые 100 профилей." : "Проверка завершена."
        }
    }

    func cancel() { scanTask?.cancel() }
}
