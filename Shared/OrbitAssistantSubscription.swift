import Foundation

struct OrbitSubscriptionSource: Codable, Hashable, Identifiable {
    let id: UUID
    let url: String
    var title: String
    var updatedAt: Date
}
enum OrbitSubscriptionRules {
    static func url(_ input: String) throws -> URL {
        guard input.utf8.count <= 8192, let c = URLComponents(string: input),
              c.scheme == "https", let host = c.host, !host.isEmpty,
              c.user == nil, c.password == nil, c.fragment == nil,
              let url = c.url else { throw OrbitProfile.Failure.invalid }
        return url
    }
    // A malformed or partially unsupported subscription must not silently delete
    // old profiles. Refresh is all-or-nothing for supported share-link entries.
    static func entries(_ input: String) throws -> [String] {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= OrbitProfile.maxBytes else { throw OrbitProfile.Failure.tooLarge }
        if text.hasPrefix("{") { return [try OrbitProfile.single(text)] }
        let body: String
        if !text.contains("://"), let bytes = OrbitProfile.decode64(text),
           let decoded = String(data: bytes, encoding: .utf8) { body = decoded }
        else { body = text }
        var seen = Set<String>(), result: [String] = []
        for line in body.components(separatedBy: .newlines) {
            let item = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if item.isEmpty { continue }
            let valid = try OrbitProfile.single(item)
            if seen.insert(valid).inserted { result.append(valid) }
            guard result.count <= 500 else { throw OrbitProfile.Failure.tooLarge }
        }
        guard !result.isEmpty else { throw OrbitProfile.Failure.invalid }
        return result
    }
    static func diff(previous: [String], incoming: [String]) -> (added: Int, removed: Int, unchanged: Int) {
        let a = Set(previous), b = Set(incoming)
        return (b.subtracting(a).count, a.subtracting(b).count, a.intersection(b).count)
    }
}
enum OrbitAssistantIntent: String, CaseIterable {
    case recommend, security, speed, dns, subscriptions, status, engine, routing, unknown
    static func classify(_ text: String, previous: Self? = nil) -> Self {
        let s = text.lowercased().replacingOccurrences(of: "ё", with: "е")
        // No URI, arbitrary code or credential interpretation.
        if s.contains("://") || s.contains("stlth_") || s.contains("{") { return .unknown }
        if s.contains("маршрут") || s.contains("routing") { return .routing }
        if s.contains("ядро") || s.contains("ядра") || s.contains("движок") || s.contains("ferrum") || s.contains("mihomo") || s.contains("sing-box") || s.contains("xray") { return .engine }
        if s.contains("подписк") || s.contains("обновить сервер") { return .subscriptions }
        if s.contains("dns") || s.contains("днс") { return .dns }
        if s.contains("безопас") || s.contains("утеч") || s.contains("kill switch") || s.contains("защит") { return .security }
        if s.contains("медлен") || s.contains("скорост") || s.contains("пинг") || s.contains("задержк") { return .speed }
        if s.contains("сервер") || s.contains("подбер") || s.contains("подбор") { return .recommend }
        if s.contains("статус") || s.contains("подключен") || s.contains("работает vpn") { return .status }
        if ["как", "почему", "что дальше", "что делать", "почему?", "как?"].contains(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return previous ?? .unknown }
        return .unknown
    }
}
