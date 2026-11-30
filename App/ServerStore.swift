import Foundation
import Combine
import Security

struct OrbitServer: Codable, Identifiable, Hashable {
    var id = UUID()
    let link: String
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
    private var storageReady = true
    private var keychainQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.orbitvpn.servers",
         kSecAttrAccount as String: "profiles"]
    }
    init() {
        var query = keychainQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess {
            if let data = item as? Data, let saved = try? JSONDecoder().decode([OrbitServer].self, from: data) {
                servers = saved; selected = saved.first?.id
            } else { storageReady = false; message = "Ошибка чтения защищённого хранилища" }
        } else if status == errSecItemNotFound {
            if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([OrbitServer].self, from: data) {
                servers = saved; selected = saved.first?.id
                do { try save(); try FileManager.default.removeItem(at: file) }
                catch { message = "Не удалось перенести старые профили в Keychain" }
            }
        } else { storageReady = false; message = "Keychain недоступен. Проверьте подпись приложения." }
    }
    var link: String { servers.first { $0.id == selected }?.link ?? "" }
    nonisolated static func decode64(_ value: String) -> Data? {
        var s = value.components(separatedBy: .whitespacesAndNewlines).joined().replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        s += String(repeating: "=", count: (4 - s.count % 4) % 4)
        return Data(base64Encoded: s)
    }
    func save() throws {
        guard storageReady else { throw NSError(domain: "ORBIT.Storage", code: 1) }
        let data = try JSONEncoder().encode(servers)
        let attrs: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(keychainQuery as CFDictionary, attrs as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw NSError(domain: "ORBIT.Storage", code: Int(status)) }
        var insert = keychainQuery
        attrs.forEach { insert[$0.key] = $0.value }
        let added = SecItemAdd(insert as CFDictionary, nil)
        guard added == errSecSuccess else { throw NSError(domain: "ORBIT.Storage", code: Int(added)) }
    }
    func add(_ input: String) async {
        guard storageReady else { message = "Keychain недоступен"; return }
        busy = true; defer { busy = false }; message = ""
        do {
            var body = input.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: body), url.scheme == "https", !body.contains(where: { $0.isWhitespace }) {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), data.count <= 2_000_000, let value = String(data: data, encoding: .utf8) else { throw URLError(.badServerResponse) }; body = value
            }
            if !body.contains("://"), let data = Self.decode64(body), let decoded = String(data: data, encoding: .utf8) { body = decoded }
            let links = body.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { OrbitSettings.supportedLink($0) }
            guard !links.isEmpty else { message = "Не найдены поддерживаемые ссылки"; return }
            var known = Set(servers.map(\.link)); for link in links where known.insert(link).inserted { servers.append(OrbitServer(link: link)) }
            if selected == nil { selected = servers.first?.id }; try save(); message = "Imported \(links.count) supported entries"
        } catch { message = "Не удалось импортировать подписку" }
    }
}
