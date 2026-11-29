import Foundation

public struct UpdatedConnection: Decodable, Sendable {
    public let connection_url: String
    public let server_id: Int
    public let xray_config: String?
    public let awg_config: String?
}

public enum ConfigurationEditor {
    public static func xrayBody(json: String, loopbacks: Bool? = nil, publicKey: String? = nil) throws -> Data {
        guard let data = json.data(using: .utf8), (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { throw APIError.invalidSettings }
        var body: [String: Any] = ["xray_config": json]
        if let loopbacks { body["use_loopbacks"] = loopbacks }
        if let publicKey { body["public_key"] = publicKey }
        return try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    }
    public static func validateSettings(_ data: Data) throws {
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any], let location = o["location_id"] as? Int, location > 0, let proto = o["protocol"] as? String, ["vless","trojan","trojan-2901","hysteria2","vless-2410","shadowsocks-2022","wg","amnezia-wg-2","openflux"].contains(proto) else { throw APIError.invalidSettings }
        let x = o["use_xhttp"] as? Bool == true, g = o["use_grpc"] as? Bool == true
        guard !(x && g), !(o["grpc_multi_mode"] as? Bool == true && !g), !(o["use_salamander"] as? Bool == true && proto != "hysteria2") else { throw APIError.invalidSettings }
        if o["dns_preset"] as? String == "custom" {
            guard let raw = o["custom_dns_url"] as? String, let url = URLComponents(string: raw), url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty else { throw APIError.invalidSettings }
        }
        if let ids = o["server_ids"] { guard let list = ids as? [Int], (1...50).contains(list.count), list.allSatisfy({$0 > 0}), o["server_id"] == nil else { throw APIError.invalidSettings } }
    }
}

extension Client {
    public func updateXray(id: Int, json: String, loopbacks: Bool? = nil, publicKey: String? = nil, confirmed: Bool = false) async throws -> UpdatedConnection {
        guard confirmed else { throw APIError.confirmationRequired }
        guard id > 0 else { throw APIError.invalidSettings }
        let body = try ConfigurationEditor.xrayBody(json: json, loopbacks: loopbacks, publicKey: publicKey)
        let data = try await request("/configs/\(id)/XrayConfig", method: "PATCH", body: body)
        return try JSONDecoder().decode(ResultEnvelope<UpdatedConnection>.self, from: data).data
    }
    public func updateAndReadConnection(id: Int, reviewedJSON: Data, confirmed: Bool = false) async throws -> UpdatedConnection {
        let data = try await updateSettings(id: id, reviewedJSON: reviewedJSON, confirmed: confirmed)
        return try JSONDecoder().decode(ResultEnvelope<UpdatedConnection>.self, from: data).data
    }
    public func serverStats(id: Int) async throws -> Data {
        guard id > 0 else { throw APIError.invalidSettings }
        return try await request("/configs/\(id)/serverStats")
    }
}
