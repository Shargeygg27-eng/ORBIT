import Foundation
import Combine

struct OrbitServer: Codable, Identifiable, Hashable {
    var id = UUID()
    let link: String
    var stealthSurfConfigID: Int? = nil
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
    private let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("servers.json")
    init() { if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([OrbitServer].self, from: data) { servers = saved; selected = saved.first?.id } }
    var link: String { servers.first { $0.id == selected }?.link ?? "" }
    nonisolated static func decode64(_ value: String) -> Data? { OrbitProfile.decode64(value) }
    func save() throws { try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true); try JSONEncoder().encode(servers).write(to: file, options: [.atomic, .completeFileProtection]) }
    // Atomic upsert: preserve the local UUID and never restart the tunnel implicitly.
    func importStealthSurf(configID: Int, link: String) throws {
        guard configID > 0 else { throw OrbitProfile.Failure.invalid }
        let link = try OrbitProfile.single(link)
        var next = servers
        if let index = next.firstIndex(where: { $0.stealthSurfConfigID == configID }) {
            next[index] = OrbitServer(id: next[index].id, link: link, stealthSurfConfigID: configID)
        } else {
            next.append(OrbitServer(link: link, stealthSurfConfigID: configID))
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
        servers = next
        selected = next.first(where: { $0.stealthSurfConfigID == configID })?.id
    }
    func add(_ input: String) async {
        guard !busy else { return }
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
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
            servers = next
            if selected == nil { selected = servers.first?.id }
            message = "Добавлено профилей: \(added)"
        } catch { message = "Не удалось импортировать профиль. Проверьте формат и сеть." }
    }
}
