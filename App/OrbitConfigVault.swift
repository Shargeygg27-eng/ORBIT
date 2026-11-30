import Foundation
import Security

enum OrbitConfigVault {
    private static let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.orbitvpn.config", kSecAttrAccount as String: "manual"]
    static func read() throws -> String {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let data = item as? Data, let value = String(data: data, encoding: .utf8) else { throw NSError(domain: "ORBIT.Config", code: Int(status)) }
        return value
    }
    static func save(_ value: String) throws {
        guard value.utf8.count <= 256 * 1024,
              let root = try JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any],
              let outbounds = root["outbounds"] as? [[String: Any]], outbounds.count == 1,
              let kind = outbounds.first?["protocol"] as? String,
              ["vless", "vmess", "trojan", "shadowsocks", "hysteria2", "hysteria", "wireguard"].contains(kind)
        else { throw NSError(domain: "ORBIT.Config", code: 1) }
        let attrs: [String: Any] = [kSecValueData as String: Data(value.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let result = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if result == errSecSuccess { return }
        guard result == errSecItemNotFound else { throw NSError(domain: "ORBIT.Config", code: Int(result)) }
        var insert = query; attrs.forEach { insert[$0.key] = $0.value }
        let status = SecItemAdd(insert as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: "ORBIT.Config", code: Int(status)) }
    }
    static func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw NSError(domain: "ORBIT.Config", code: Int(status)) }
    }
}
