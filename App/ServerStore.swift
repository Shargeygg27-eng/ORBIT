import Foundation
import Combine

struct OrbitServer: Codable, Identifiable, Hashable {
    var id = UUID()
    let link: String
    var stealthSurfConfigID: Int? = nil
    var probeSamples: [OrbitProbeSample]? = nil
    var networkObservations: [OrbitNetworkObservation]? = nil
    var latestTCPProbe: OrbitProbeSample? { probeSamples?.last(where: { $0.method == "tcp" }) }
    var subscription: OrbitSubscriptionSource? = nil
    var favorite: Bool? = nil
    var customName: String? = nil
    var mapCountry: String? = nil
    var mapLocation: OrbitMapLocation? { mapCountry == "none" ? nil : OrbitMapLocation.find(mapCountry) ?? OrbitMapLocation.declared(name) }
    var name: String {
        if let customName, !customName.isEmpty { return customName }
        if let fragment = URLComponents(string: link)?.fragment, !fragment.isEmpty { return fragment }
        if link.hasPrefix("vmess://"), let data = ServerStore.decode64(String(link.dropFirst(8))), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { return obj["ps"] as? String ?? obj["add"] as? String ?? "VMess" }
        if link.hasPrefix("{"), let root = try? JSONSerialization.jsonObject(with: Data(link.utf8)) as? [String: Any], let outbound = (root["outbounds"] as? [[String: Any]])?.first { return outbound["tag"] as? String ?? outbound["protocol"] as? String ?? "JSON" }
        return URLComponents(string: link)?.host ?? "Server"
    }
}
@MainActor final class ServerStore: ObservableObject {
    @Published var servers: [OrbitServer] = []
    @Published var selected: UUID?
    @Published var message = ""
    @Published var busy = false
    @Published private(set) var vaultAvailable = false
    private let vault = OrbitVault(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
    init() { reloadVault() }
    func reloadVault() {
        guard !vaultAvailable else { return }
        do {
            let loaded = try vault.load()
            var pruned = loaded
            for index in pruned.indices {
                if let observations = pruned[index].networkObservations {
                    pruned[index].networkObservations = OrbitNetworkObservation.recent(observations)
                }
            }
            servers = loaded
            vaultAvailable = true
            if pruned != loaded, (try? vault.save(pruned)) != nil { servers = pruned }
            selected = servers.first?.id
            message = ""
        } catch {
            vaultAvailable = false
            message = "Не удалось открыть хранилище. Старые данные не изменены."
        }
    }
    private func persist(_ next: [OrbitServer]) throws {
        guard vaultAvailable else { throw OrbitVault.Failure.key }
        try vault.save(next)
    }
    var link: String { servers.first { $0.id == selected }?.link ?? "" }
    nonisolated static func decode64(_ value: String) -> Data? { OrbitProfile.decode64(value) }
    func save() throws { try persist(servers) }
    // Atomic upsert: preserve the local UUID and never restart the tunnel implicitly.
    func importStealthSurf(configID: Int, link: String) throws {
        guard configID > 0 else { throw OrbitProfile.Failure.invalid }
        let link = try OrbitProfile.single(link)
        var next = servers
        if let index = next.firstIndex(where: { $0.stealthSurfConfigID == configID }) {
            let previous = next[index]
            next[index] = OrbitServer(id: previous.id, link: link, stealthSurfConfigID: configID, probeSamples: previous.link == link ? previous.probeSamples : nil, networkObservations: previous.link == link ? previous.networkObservations : nil, favorite: previous.favorite, customName: previous.customName, mapCountry: previous.mapCountry)
        } else {
            next.append(OrbitServer(link: link, stealthSurfConfigID: configID))
        }
        try persist(next)
        servers = next
        selected = next.first(where: { $0.stealthSurfConfigID == configID })?.id
    }
    // Atomic API batch import. Preserve selection and never reconnect implicitly.
    func syncStealthSurf(_ profiles: [(Int, String)]) throws -> Int {
        var next = servers
        var count = 0
        var seen = Set<Int>()
        for (configID, raw) in profiles {
            guard configID > 0, !seen.contains(configID), let link = try? OrbitProfile.single(raw) else { continue }
            seen.insert(configID)
            if let index = next.firstIndex(where: { $0.stealthSurfConfigID == configID }) {
                let previous = next[index]
                if previous.link != link {
                    next[index] = OrbitServer(id: previous.id, link: link, stealthSurfConfigID: configID, favorite: previous.favorite, customName: previous.customName, mapCountry: previous.mapCountry)
                }
            } else {
                next.append(OrbitServer(link: link, stealthSurfConfigID: configID))
            }
            count += 1
        }
        guard count > 0 else { return 0 }
        try persist(next)
        servers = next
        if selected == nil { selected = next.first?.id }
        return count
    }
    func recordProbe(id: UUID, testedLink: String, delay: Int?, network: String? = nil, transportRevision: String? = nil, method: String? = nil, unsupported: Bool? = nil) throws {
        guard let index = servers.firstIndex(where: { $0.id == id && $0.link == testedLink }) else { return }
        var next = servers
        var samples = next[index].probeSamples ?? []
        samples.append(OrbitProbeSample(date: Date(), delay: delay, network: network, transportRevision: transportRevision, method: method, unsupported: unsupported))
        next[index].probeSamples = Array(samples.suffix(5))
        try persist(next)
        servers = next
    }
    // Persist each completed bounded probe batch once, preserving unrelated edits.
    func recordProbeBatch(_ readings: [(id: UUID, link: String, sample: OrbitProbeSample)]) throws {
        var next = servers
        var changed = false
        var indexed: [UUID: Int] = [:]
        for (index, server) in next.enumerated() where indexed[server.id] == nil { indexed[server.id] = index }
        for reading in readings {
            guard let index = indexed[reading.id], next[index].link == reading.link else { continue }
            next[index].probeSamples = Array(((next[index].probeSamples ?? []) + [reading.sample]).suffix(5))
            changed = true
        }
        guard changed else { return }
        try persist(next)
        servers = next
    }
    func recordNetworkObservation(_ status: OrbitTunnelStatus) throws {
        guard UserDefaults.standard.object(forKey: "orbit.network.memory") as? Bool ?? true,
              let id = status.activeProfileID, let entry = status.networkObservation,
              let index = servers.firstIndex(where: { $0.id == id }),
              !(servers[index].networkObservations ?? []).contains(where: { $0.episode == entry.episode }),
              let revision = status.profileRevision,
              OrbitNetworkObservation.profileRevision(servers[index].link) == revision else { return }
        var next = servers
        next[index].networkObservations = OrbitNetworkObservation.recent((next[index].networkObservations ?? []) + [entry])
        try persist(next)
        servers = next
    }
    func clearNetworkMemory() throws {
        var next = servers
        for index in next.indices { next[index].networkObservations = nil }
        try persist(next)
        servers = next
    }
    func ranked(mode: OrbitAdaptiveRank.Mode, network: String?) -> [OrbitServer] {
        let settings = OrbitNetworkSettings.load()
        let resolved = settings.resolvedForNetwork(network)
        let revision = OrbitNetworkObservation.policyRevision(resolved)
        let useMemory = UserDefaults.standard.object(forKey: "orbit.network.memory") as? Bool ?? true
        return servers.compactMap { server -> (OrbitServer, Double)? in
            guard (try? OrbitConfigEngine.validateSelection(server.link, settings: resolved)) != nil,
                  let score = OrbitAdaptiveRank.score(server.probeSamples ?? [], mode: mode, network: network, transportRevision: settings.effectiveTransport.revision, method: "tcp") else { return nil }
            // A small tie-break in stability mode only, never a substitute for
            // a fresh successful TCP observation.
            let count = useMemory && mode == .stability && network != nil && revision != nil
                ? OrbitNetworkObservation.recent(server.networkObservations ?? []).filter { $0.network == network && $0.policyRevision == revision }.count : 0
            return (server, score - Double(min(count, 3)) * 5)
        }.sorted { $0.1 < $1.1 }.map { $0.0 }
    }
    func recommended(mode: OrbitAdaptiveRank.Mode, network: String? = nil) -> OrbitServer? {
        ranked(mode: mode, network: network).first
    }
    func failoverPlan(mode: OrbitAdaptiveRank.Mode, network: String?) -> OrbitFailoverPlan? {
        guard let selected, let current = servers.first(where: { $0.id == selected }) else { return nil }
        var links: Set<String> = [current.link]
        let candidates = ranked(mode: mode, network: network).filter { $0.id != selected && links.insert($0.link).inserted }
        return OrbitFailoverPlan(primaryID: selected, alternatives: candidates.prefix(2).map { .init(id: $0.id, link: $0.link) })
    }
    var subscriptions: [OrbitSubscriptionSource] {
        var seen = Set<UUID>()
        return servers.compactMap(\.subscription).filter { seen.insert($0.id).inserted }
    }
    func previewSubscription(url: String, source: OrbitSubscriptionSource? = nil) async throws -> OrbitSubscriptionPreview {
        guard vaultAvailable, !busy else { throw OrbitVault.Failure.key }
        busy = true; defer { busy = false }
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let validated = try OrbitSubscriptionRules.url(trimmed)
        let old = source.map { item in servers.filter { $0.subscription?.id == item.id }.map(\.link) } ?? []
        if source == nil, subscriptions.contains(where: { $0.url == trimmed }) { throw OrbitProfile.Failure.invalid }
        let links = try await OrbitSubscriptionDownload.fetch(trimmed)
        return OrbitSubscriptionPreview(source: source ?? .init(id: UUID(), url: trimmed, title: validated.host ?? "Подписка", updatedAt: Date()), oldLinks: old, links: links)
    }
    func applySubscription(_ preview: OrbitSubscriptionPreview) throws {
        guard !busy, vaultAvailable else { throw OrbitVault.Failure.key }
        let existing = servers.filter { $0.subscription?.id == preview.source.id }
        guard existing.map(\.link) == preview.oldLinks,
              !subscriptions.contains(where: { $0.id != preview.source.id && $0.url == preview.source.url }) else { throw OrbitProfile.Failure.invalid }
        var source = preview.source; source.updatedAt = Date()
        var next = servers.filter { $0.subscription?.id != source.id }
        var indexed: [String: OrbitServer] = [:]
        for server in existing where indexed[server.link] == nil { indexed[server.link] = server }
        for link in preview.links {
            var server = indexed[link] ?? OrbitServer(link: link)
            server.subscription = source
            next.append(server)
        }
        try persist(next)
        servers = next
        if selected == nil || !next.contains(where: { $0.id == selected }) { selected = next.first?.id }
    }
    func removeSubscription(_ id: UUID) throws {
        let next = servers.filter { $0.subscription?.id != id }
        try persist(next); servers = next
        if !next.contains(where: { $0.id == selected }) { selected = next.first?.id }
    }
    func updateProfile(_ id: UUID, favorite: Bool? = nil, name: String? = nil, country: String? = nil) throws {
        guard let i = servers.firstIndex(where: { $0.id == id }) else { return }
        var next = servers
        if let favorite { next[i].favorite = favorite }
        if let country { next[i].mapCountry = country }
        if let name { next[i].customName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)) }
        try persist(next); servers = next
    }
    func add(_ input: String) async {
        guard !busy, vaultAvailable else { return }
        busy = true; defer { busy = false }; message = ""
        do {
            let body = input.trimmingCharacters(in: .whitespacesAndNewlines)
            if body.hasPrefix("https://") {
                message = "Откройте менеджер подписок для защищённого импорта HTTPS."
                return
            }
            let links = try OrbitProfile.entries(body)
            var next = servers
            var known = Set(next.map(\.link))
            for link in links where known.insert(link).inserted { next.append(OrbitServer(link: link)) }
            let added = next.count - servers.count
            try persist(next)
            servers = next
            if selected == nil { selected = servers.first?.id }
            message = "Добавлено профилей: \(added)"
        } catch { message = "Не удалось импортировать профиль. Проверьте формат и сеть." }
    }
}
