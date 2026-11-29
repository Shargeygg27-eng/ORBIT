import Foundation
import Combine

struct OrbitServer: Codable, Identifiable, Hashable {
    var id = UUID()
    let link: String
    var stealthSurfConfigID: Int? = nil
    var name: String {
        if let fragment = URLComponents(string: link)?.fragment, !fragment.isEmpty { return fragment }
        if link.hasPrefix("vmess://"), let data = ServerStore.decode64(String(link.dropFirst(8))), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { return obj["ps"] as? String ?? obj["add"] as? String ?? "VMess" }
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
    nonisolated static func decode64(_ value: String) -> Data? {
        var s = value.components(separatedBy: .whitespacesAndNewlines).joined().replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        s += String(repeating: "=", count: (4 - s.count % 4) % 4)
        return Data(base64Encoded: s)
    }
    func save() throws { try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true); try JSONEncoder().encode(servers).write(to: file, options: [.atomic, .completeFileProtection]) }
    // Atomic upsert: preserve the local UUID and never restart the tunnel implicitly.
    func importStealthSurf(configID: Int, link: String) throws {
        guard configID > 0, (link.hasPrefix("vless://") || link.hasPrefix("vmess://")),
              !link.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }) else {
            throw NSError(domain: "ORBIT", code: 10, userInfo: [NSLocalizedDescriptionKey: "Поддерживаются только VLESS и VMess"])
        }
        var next = servers
        if let index = next.firstIndex(where: { $0.stealthSurfConfigID == configID }) {
            next[index] = OrbitServer(id: next[index].id, link: link, stealthSurfConfigID: configID)
        } else {
            next.append(OrbitServer(link: link, stealthSurfConfigID: configID))
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
        servers = next
        if selected == nil { selected = next.first?.id }
    }
    func add(_ input: String) async {
        busy = true; defer { busy = false }; message = ""
        do {
            var body = input.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: body), url.scheme == "https", !body.contains(where: { $0.isWhitespace }) {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), data.count <= 2_000_000, let value = String(data: data, encoding: .utf8) else { throw URLError(.badServerResponse) }; body = value
            }
            if !body.contains("://"), let data = Self.decode64(body), let decoded = String(data: data, encoding: .utf8) { body = decoded }
            let links = body.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.hasPrefix("vless://") || $0.hasPrefix("vmess://") }
            guard !links.isEmpty else { message = "No supported VLESS or VMess links found"; return }
            var known = Set(servers.map(\.link)); for link in links where known.insert(link).inserted { servers.append(OrbitServer(link: link)) }
            if selected == nil { selected = servers.first?.id }; try save(); message = "Imported \(links.count) supported entries"
        } catch { message = "Import failed: \(error.localizedDescription)" }
    }
}
