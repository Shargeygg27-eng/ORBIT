import Foundation
import Combine

struct OrbitServer: Codable, Identifiable, Hashable {
    var id = UUID()
    let link: String
    var stealthSurfConfigID: Int? = nil
    var probeSamples: [OrbitProbeSample]? = nil
    var name: String {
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
            servers = try vault.load()
            selected = servers.first?.id
            vaultAvailable = true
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
            next[index] = OrbitServer(id: previous.id, link: link, stealthSurfConfigID: configID, probeSamples: previous.link == link ? previous.probeSamples : nil)
        } else {
            next.append(OrbitServer(link: link, stealthSurfConfigID: configID))
        }
        try persist(next)
        servers = next
        selected = next.first(where: { $0.stealthSurfConfigID == configID })?.id
    }
    func recordProbe(id: UUID, testedLink: String, delay: Int?, network: String? = nil, transportRevision: String? = nil) throws {
        guard let index = servers.firstIndex(where: { $0.id == id && $0.link == testedLink }) else { return }
        var next = servers
        var samples = next[index].probeSamples ?? []
        samples.append(OrbitProbeSample(date: Date(), delay: delay, network: network, transportRevision: transportRevision))
        next[index].probeSamples = Array(samples.suffix(5))
        try persist(next)
        servers = next
    }
    func ranked(mode: OrbitAdaptiveRank.Mode, network: String?) -> [OrbitServer] {
        servers.compactMap { server -> (OrbitServer, Double)? in
            guard let score = OrbitAdaptiveRank.score(server.probeSamples ?? [], mode: mode, network: network, transportRevision: OrbitNetworkSettings.load().effectiveTransport.revision) else { return nil }
            return (server, score)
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
    func add(_ input: String) async {
        guard !busy, vaultAvailable else { return }
        busy = true; defer { busy = false }; message = ""
        do {
            var body = input.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: body), url.scheme == "https", !body.contains(where: { $0.isWhitespace }) {
                let session = URLSession(configuration: .ephemeral)
                defer { session.finishTasksAndInvalidate() }
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, http.url?.scheme == "https", (200..<300).contains(http.statusCode), data.count <= 2_000_000, let value = String(data: data, encoding: .utf8) else { throw URLError(.badServerResponse) }; body = value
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
