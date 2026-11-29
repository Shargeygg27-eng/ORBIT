import Foundation

/// Host app must implement secure import and any explicitly authorized reconnect.
public struct ConnectionSnapshot: Sendable, Equatable {
    private static let supportedSchemes: Set<String> = ["vless", "trojan", "vmess", "ss", "hysteria2", "hy2", "awg", "amneziawg", "wireguard", "wg", "tuic"]
    public let configID: Int
    public let connectionURL: String
    public init(configID: Int, connectionURL: String) throws {
        guard configID > 0, let url = URLComponents(string: connectionURL),
              let scheme = url.scheme?.lowercased(),
              Self.supportedSchemes.contains(scheme),
              !connectionURL.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }),
              connectionURL.count > scheme.count + 3 else { throw APIError.invalidSettings }
        self.configID = configID
        self.connectionURL = connectionURL
    }
}
public enum ConnectionSync {
    public static func snapshot(id: Int, configs: [VPNConfig]) throws -> ConnectionSnapshot {
        guard let config = configs.first(where: { $0.id == id }), let link = config.connection_url else { throw APIError.invalidResponse }
        return try ConnectionSnapshot(configID: id, connectionURL: link)
    }
}
extension Client {
    public func refreshConnection(id: Int) async throws -> ConnectionSnapshot {
        try ConnectionSync.snapshot(id: id, configs: await configs())
    }
}
