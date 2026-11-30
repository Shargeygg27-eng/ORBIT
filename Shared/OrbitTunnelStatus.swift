import Foundation

struct OrbitTunnelStatus: Codable {
    static let request = Data("orbit.status.v1".utf8)
    let version: String?
    let bridge: String
    let bridgeConnected: Bool
    let engineRunning: Bool
    let dnsMode: String
    let quietLogs: Bool
    let hasDirectRules: Bool
    let mtu: Int
    let sampledAt: Date
    let startedAt: Date?
    let recovering: Bool
    let recoveryCount: Int
    let lastRecovery: Date?
    let activeProfileID: UUID?
    let failoverCount: Int
    let remainingAlternatives: Int
    var geodata: String? = nil
    var geoUpdatePending: Bool? = nil
    var activeEngine: String? = nil
    var smartRouting: Bool? = nil
    var strictProtection: Bool? = nil
    var failClosed: Bool? = nil
    var ipv4DefaultRoute: Bool? = nil
    var ipv6DefaultRoute: Bool? = nil
    var memoryFootprintBytes: UInt64? = nil
    var memorySampledPeakBytes: UInt64? = nil
    var requestedBridge: String? = nil
    var bridgeFallbackReason: String? = nil
    var controllerVersion: String? = nil
    var networkObservation: OrbitNetworkObservation? = nil
    var profileRevision: String? = nil
    var lastEngineRecovery: String? = nil
    var sessionIdentity: UUID? = nil
    var dnsFallbackConfigured: Bool? = nil
    var dnsTimeoutMs: Int? = nil
    var dnsCacheConfigured: Bool? = nil
}
