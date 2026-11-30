import Foundation
import CryptoKit

/// Local, bounded observations of the running extension. These are NOT
/// measurements of remote proxy authentication, throughput or internet access.
struct OrbitNetworkObservation: Codable, Hashable {
    let episode: UUID
    let date: Date
    let network: String
    let engine: String
    let bridge: String
    let mtu: Int
    let policyRevision: String

    static func profileRevision(_ profile: String) -> String? {
        guard let canonical = try? OrbitProfile.single(profile) else { return nil }
        return digest(Data(canonical.utf8))
    }
    static func policyRevision(_ settings: OrbitNetworkSettings) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let bytes = try? encoder.encode(settings) else { return nil }
        return digest(bytes)
    }
    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func recent(_ entries: [Self], now: Date = Date()) -> [Self] {
        Array(entries.filter { (0...30 * 86400).contains(now.timeIntervalSince($0.date)) }
            .sorted { $0.date < $1.date }.suffix(24))
    }
}
