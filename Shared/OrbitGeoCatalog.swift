import Foundation
struct OrbitGeoCatalog: Decodable {
    let geoip: [String]
    let geosite: [String]
    let geoipVersion: String
    let geositeVersion: String
    static func load() -> Self? {
        guard let url = Bundle.main.url(forResource: "orbit-geo-catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
    func codes(_ kind: OrbitNetworkSettings.Kind) -> [String] {
        kind == .geoip ? geoip : kind == .geosite ? geosite : []
    }
    func contains(_ rule: OrbitNetworkSettings.Rule) -> Bool {
        guard rule.kind == .geoip || rule.kind == .geosite else { return true }
        return codes(rule.kind).contains(rule.value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
    }
}
