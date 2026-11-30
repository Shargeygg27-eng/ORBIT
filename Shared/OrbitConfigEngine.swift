import Foundation

/// A single reviewed outbound shared by the Xray/Ferrum/transport adapters.
/// Original profiles remain unchanged in the vault. No imported routing,
/// inbounds, or auxiliary outbound may silently become part of the tunnel.
enum OrbitConfigEngine {
    static func canonical(_ profile: String) throws -> String {
        try OrbitProfile.coreInput(profile)
    }
    static func outbound(_ profile: String, convert: (String) throws -> String) throws -> [String: Any] {
        let input = try canonical(profile)
        return try singleOutboundJSON(input.hasPrefix("{") ? input : convert(input))
    }
    static func singleOutboundJSON(_ json: String) throws -> [String: Any] {
        guard json.utf8.count <= OrbitProfile.maxBytes,
              let root = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let outbounds = root["outbounds"] as? [[String: Any]], outbounds.count == 1,
              let outbound = outbounds.first, let proto = outbound["protocol"] as? String,
              OrbitProfile.jsonProtocols.contains(proto) else { throw OrbitProfile.Failure.unsupported }
        // This release supports only one outbound and no unresolved imported
        // proxy dependencies. Do not remove dependency fields to force a match.
        guard outbound["proxySettings"] == nil,
              (outbound["streamSettings"] as? [String: Any]).flatMap({ $0["sockopt"] as? [String: Any] })?["dialerProxy"] == nil
        else { throw OrbitProfile.Failure.unsupported }
        return ["outbounds": [outbound]]
    }
    static func validateSelection(_ profile: String, settings: OrbitNetworkSettings) throws {
        try settings.validate()
        _ = try canonical(profile)
        guard OrbitEngineCompatibility.reason(settings.effectiveEngine, profile: profile, settings: settings) == nil else {
            throw OrbitProfile.Failure.unsupported
        }
    }
}
