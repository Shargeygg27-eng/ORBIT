import Foundation

/// Retains the complete user-reviewed payload, including unknown settings.
public struct SettingsDraft {
    public let configID: Int
    private var fields: [String: Any]
    public init(configID: Int, completeJSON: Data) throws {
        guard configID > 0, let fields = try JSONSerialization.jsonObject(with: completeJSON) as? [String: Any] else { throw APIError.invalidSettings }
        try ConfigurationEditor.validateSettings(completeJSON)
        self.configID = configID
        self.fields = fields
    }
    public mutating func setLocation(_ id: Int) throws {
        guard id > 0 else { throw APIError.invalidSettings }
        fields["location_id"] = id
        fields.removeValue(forKey: "server_id")
        fields.removeValue(forKey: "server_ids")
    }
    public mutating func setTransport(xhttp: Bool, grpc: Bool) throws {
        guard !(xhttp && grpc) else { throw APIError.invalidSettings }
        fields["use_xhttp"] = xhttp
        fields["use_grpc"] = grpc
        if !grpc { fields["grpc_multi_mode"] = false }
    }
    public static let protocols = ["vless","trojan","trojan-2901","hysteria2","vless-2410","shadowsocks-2022","wg","amnezia-wg-2","openflux"]
    public var location: Int { fields["location_id"] as? Int ?? 0 }
    public var protocolName: String { fields["protocol"] as? String ?? "" }
    public var transport: String { fields["use_xhttp"] as? Bool == true ? "xhttp" : (fields["use_grpc"] as? Bool == true ? "grpc" : "default") }
    public mutating func setProtocol(_ value: String) throws {
        guard Self.protocols.contains(value) else { throw APIError.invalidSettings }
        if value != protocolName {
            fields["protocol"] = value
            fields.removeValue(forKey: "server_id")
            fields.removeValue(forKey: "server_ids")
            if value != "hysteria2" { fields["use_salamander"] = false }
        }
    }
    public func reviewedPayload() throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: fields, options: [.prettyPrinted, .sortedKeys])
        try ConfigurationEditor.validateSettings(data)
        return data
    }
}

extension SettingsDraft {
    public var customDNSURL: String { fields["custom_dns_url"] as? String ?? "" }
    public var dnsPreset: String { fields["dns_preset"] as? String ?? "" }
    public var grpcMultiMode: Bool { fields["grpc_multi_mode"] as? Bool == true }
    public var loopbacks: Bool? { fields["use_loopbacks"] as? Bool }
    public mutating func setLoopbacks(_ enabled: Bool) throws {
        guard loopbacks != nil, ["vless","trojan","trojan-2901","vless-2410"].contains(protocolName) else { throw APIError.invalidSettings }
        fields["use_loopbacks"] = enabled
    }
    public var salamander: Bool { fields["use_salamander"] as? Bool == true }
    public mutating func setCustomDNS(_ url: String) throws {
        var copy = self
        copy.fields["dns_preset"] = "custom"
        copy.fields["custom_dns_url"] = url
        _ = try copy.reviewedPayload()
        self = copy
    }
    public mutating func setGRPCMultiMode(_ enabled: Bool) throws {
        guard !enabled || transport == "grpc" else { throw APIError.invalidSettings }
        fields["grpc_multi_mode"] = enabled
    }
    public mutating func setSalamander(_ enabled: Bool) throws {
        guard !enabled || protocolName == "hysteria2" else { throw APIError.invalidSettings }
        fields["use_salamander"] = enabled
    }
}

public enum AdvancedFlag: String, CaseIterable, Identifiable {
    case warp = "use_warp", disableReality = "disable_reality", changeSNI = "change_sni", disableSNI = "disable_sni", familyFilter = "enable_family_filter", blockTorrent = "block_bittorrent", allTraffic = "pass_all_traffic_through_vpn", randomFingerprint = "randomize_fingerprint"
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .warp: return "WARP"
        case .disableReality: return "Отключить REALITY"
        case .changeSNI: return "Изменить SNI"
        case .disableSNI: return "Отключить SNI"
        case .familyFilter: return "Семейный фильтр"
        case .blockTorrent: return "Блокировать BitTorrent"
        case .allTraffic: return "Весь трафик через VPN"
        case .randomFingerprint: return "Случайный fingerprint"
        }
    }
}
extension SettingsDraft {
    public func advancedValue(_ flag: AdvancedFlag) -> Bool? { fields[flag.rawValue] as? Bool }
    public mutating func setAdvanced(_ flag: AdvancedFlag, enabled: Bool) throws {
        guard advancedValue(flag) != nil, ["vless","trojan","trojan-2901","vless-2410"].contains(protocolName) else { throw APIError.invalidSettings }
        fields[flag.rawValue] = enabled
    }
}
