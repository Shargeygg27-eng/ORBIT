import Foundation

/// Edits an existing Xray document without replacing unrelated fields.
public struct RoutingDraft {
    private var root: [String: Any]
    public init(json: String) throws {
        guard let root = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any], let routing = root["routing"] as? [String: Any], routing["rules"] is [[String: Any]] else { throw APIError.invalidSettings }
        self.root = root
    }
    public var rules: [[String: Any]] { (root["routing"] as? [String: Any])?["rules"] as? [[String: Any]] ?? [] }
    public var balancers: [[String: Any]] { (root["routing"] as? [String: Any])?["balancers"] as? [[String: Any]] ?? [] }
    public var outboundTags: [String] { (root["outbounds"] as? [[String: Any]] ?? []).compactMap { $0["tag"] as? String } }
    public mutating func setTarget(at index: Int, tag: String, balancer: Bool = false) throws {
        guard rules.indices.contains(index), (balancer ? balancers.compactMap { $0["tag"] as? String } : outboundTags).contains(tag) else { throw APIError.invalidSettings }
        var r = rules; r[index].removeValue(forKey: balancer ? "outboundTag" : "balancerTag"); r[index][balancer ? "balancerTag" : "outboundTag"] = tag
        var routing = root["routing"] as! [String: Any]; routing["rules"] = r; root["routing"] = routing
    }
    public mutating func setStrategy(at index: Int, type: String) throws {
        guard balancers.indices.contains(index), ["random", "roundRobin", "leastPing", "leastLoad"].contains(type) else { throw APIError.invalidSettings }
        var b = balancers; var strategy = b[index]["strategy"] as? [String: Any] ?? [:]; strategy["type"] = type; b[index]["strategy"] = strategy
        var routing = root["routing"] as! [String: Any]; routing["balancers"] = b; root["routing"] = routing
    }
    public mutating func addDomainRule(domains: [String], tag: String, balancer: Bool = false) throws {
        let values = domains.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !values.isEmpty, values.allSatisfy({ !$0.isEmpty }), (balancer ? balancers.compactMap { $0["tag"] as? String } : outboundTags).contains(tag) else { throw APIError.invalidSettings }
        var r = rules
        r.append(["type": "field", "domain": values, balancer ? "balancerTag" : "outboundTag": tag])
        replaceRules(r)
    }
    public mutating func removeRule(at index: Int) throws {
        guard rules.indices.contains(index) else { throw APIError.invalidSettings }
        var r = rules; r.remove(at: index); replaceRules(r)
    }
    public mutating func moveRule(from: Int, to: Int) throws {
        guard rules.indices.contains(from), rules.indices.contains(to) else { throw APIError.invalidSettings }
        var r = rules; let item = r.remove(at: from); r.insert(item, at: to); replaceRules(r)
    }
    private mutating func replaceRules(_ rules: [[String: Any]]) {
        var routing = root["routing"] as! [String: Any]; routing["rules"] = rules; root["routing"] = routing
    }
    public func json() throws -> String { String(decoding: try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]), as: UTF8.self) }
}
