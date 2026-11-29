#if canImport(Security)
import Foundation
import Security
public enum KeyStore {
 private static let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"ORBIT.StealthSurfConnect",kSecAttrAccount as String:"api-key"]
 public static func save(_ key: String) throws {
 _ = try Client(key:key)
 let value = Data(key.utf8)
 let status = SecItemUpdate(query as CFDictionary,[kSecValueData as String:value] as CFDictionary)
 if status == errSecItemNotFound {
 var item = query; item[kSecValueData as String] = value; item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
 let result = SecItemAdd(item as CFDictionary,nil); guard result == errSecSuccess else { throw NSError(domain:NSOSStatusErrorDomain,code:Int(result)) }
 } else if status != errSecSuccess { throw NSError(domain:NSOSStatusErrorDomain,code:Int(status)) }
 }
 public static func remove() throws {
 let status = SecItemDelete(query as CFDictionary)
 guard status == errSecSuccess || status == errSecItemNotFound else { throw NSError(domain:NSOSStatusErrorDomain,code:Int(status)) }
 }
 public static func load() throws -> String? {
 var item = query; item[kSecReturnData as String] = true; item[kSecMatchLimit as String] = kSecMatchLimitOne
 var result: CFTypeRef?; let status = SecItemCopyMatching(item as CFDictionary,&result)
 if status == errSecItemNotFound { return nil }
 guard status == errSecSuccess else { throw NSError(domain:NSOSStatusErrorDomain,code:Int(status)) }
 return (result as? Data).flatMap { String(data:$0,encoding:.utf8) }
 }
}
#endif
