import Foundation
import Security
import CryptoKit

/// App-only encrypted storage. The encryption key never leaves the device Keychain.
struct OrbitVault {
    let directory: URL
    private var service: String { (Bundle.main.bundleIdentifier ?? "com.orbitvpn.client") + ".profile-vault.v1" }
    private var sealedFile: URL { directory.appendingPathComponent("profiles.vault") }
    private var legacyFile: URL { directory.appendingPathComponent("servers.json") }
    enum Failure: LocalizedError {
        case key, corrupt, migration
        var errorDescription: String? { "Защищённое хранилище недоступно. Разблокируйте устройство и повторите." }
    }
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: "AES256", kSecAttrSynchronizable as String: false]
    }
    private func key(create: Bool) throws -> SymmetricKey {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecSuccess {
            guard let data = value as? Data, data.count == 32 else { throw Failure.key }
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound, create else { throw Failure.key }
        let newKey = SymmetricKey(size: .bits256)
        var item = query
        item[kSecValueData as String] = newKey.withUnsafeBytes { Data($0) }
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let result = SecItemAdd(item as CFDictionary, nil)
        if result == errSecDuplicateItem { return try key(create: false) }
        guard result == errSecSuccess else { throw Failure.key }
        return newKey
    }
    func load() throws -> [OrbitServer] {
        let fm = FileManager.default
        if fm.fileExists(atPath: sealedFile.path) {
            let box = try AES.GCM.SealedBox(combined: Data(contentsOf: sealedFile))
            let data = try AES.GCM.open(box, using: key(create: false))
            let profiles = try JSONDecoder().decode([OrbitServer].self, from: data)
            if fm.fileExists(atPath: legacyFile.path) { try fm.removeItem(at: legacyFile) }
            return profiles
        }
        if fm.fileExists(atPath: legacyFile.path) {
            let profiles = try JSONDecoder().decode([OrbitServer].self, from: Data(contentsOf: legacyFile))
            try save(profiles)
            try fm.removeItem(at: legacyFile)
            return profiles
        }
        return []
    }
    func save(_ profiles: [OrbitServer]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(profiles)
        let encryptionKey = try key(create: !fm.fileExists(atPath: sealedFile.path))
        guard let sealed = try AES.GCM.seal(data, using: encryptionKey).combined else { throw Failure.corrupt }
        try sealed.write(to: sealedFile, options: [.atomic, .completeFileProtection])
        // The device-only key cannot be restored from an iCloud backup.
        var url = sealedFile
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }
}
