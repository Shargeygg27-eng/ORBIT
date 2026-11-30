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
        let profiles = store.servers
        guard !profiles.isEmpty else { message = "Добавьте серверы."; return }
        busy = true; completed = 0; total = profiles.count; message = ""
        scanTask = Task { [weak self] in
            guard let self else { return }
            var pending: [(id: UUID, link: String, sample: OrbitProbeSample)] = []
            defer {
                if !pending.isEmpty {
                    do { try store.recordProbeBatch(pending) } catch { self.message = "Часть результатов не удалось сохранить." }
                }
                self.busy = false; self.scanTask = nil
            }
            var offset = 0
            while offset < profiles.count {
                guard !Task.isCancelled, self.networkKind == network, [.invalid, .disconnected].contains(vpn.status) else {
                    self.message = "Проверка остановлена."; return
                }
                let constrained = ProcessInfo.processInfo.isLowPowerModeEnabled || [.serious, .critical].contains(ProcessInfo.processInfo.thermalState)
                let end = min(offset + OrbitAdaptiveRank.parallelism(constrained: constrained), profiles.count)
                // No credentials are passed into the concurrent tasks.
                let candidates = profiles[offset..<end].map { OrbitTCPProbe.endpoint($0.link) }
                let results = await withTaskGroup(of: (Int, Int?).self, returning: [Int: Int].self) { group in
                    for (index, endpoint) in candidates.enumerated() {
                        guard let endpoint else { continue }
                        group.addTask { (index, await OrbitTCPProbe.measure(endpoint)) }
                    }
                    var delays: [Int: Int] = [:]
                    for await (index, delay) in group {
                        if let delay { delays[index] = delay }
                    }
                    return delays
                }
                guard !Task.isCancelled, self.networkKind == network, [.invalid, .disconnected].contains(vpn.status),
                      OrbitNetworkSettings.load().effectiveTransport.revision == transport.revision else {
                    self.message = "Проверка остановлена: сеть или параметры изменились."; return
                }
                let readings = profiles[offset..<end].enumerated().map { index, profile in
                    (id: profile.id, link: profile.link,
                     sample: OrbitProbeSample(date: Date(), delay: results[index], network: network,
                                              transportRevision: transport.revision, method: "tcp", unsupported: candidates[index] == nil))
                }
                pending.append(contentsOf: readings)
                if pending.count >= 12 || end == profiles.count {
                    do { try store.recordProbeBatch(pending); pending.removeAll(keepingCapacity: true) }
                    catch { self.message = "Не удалось сохранить результат."; return }
                }
                self.completed += end - offset
                offset = end
            }
            self.message = "Проверка завершена."
        }
    }

    func cancel() { scanTask?.cancel() }
}
