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
    var startupMilliseconds: Int? = nil
    var engineStartupMilliseconds: Int? = nil
    var bridgeStartupMilliseconds: Int? = nil
}

 
/// Lightweight dashboard IPC. No engine health queries, no credentials or hostnames.
struct OrbitDashboardTelemetry: Codable, Equatable {
    static let request = Data("orbit.dashboard.v1".utf8)
    let session: UUID
    let sampledAt: Date
    let startedAt: Date?
    let profileID: UUID?
    let recovering: Bool
    let memoryBytes: UInt64?
    let peakBytes: UInt64?
    let probeID: UUID
    let tcpState: String
    let tcpMilliseconds: Int?
    let sentBytes: UInt64
    let receivedBytes: UInt64
    var memoryState: OrbitPerformancePolicy.Memory? = nil
    var memoryBaselineBytes: UInt64? = nil
    var pathAvailable: Bool? = nil
    var probeIntervalSeconds: Int? = nil
    var recoveryReason: String? = nil
    var memoryError: String? = nil
}

struct OrbitIPCIdentity: Codable, Equatable {
    let protocolVersion: Int
    let build: String
    let bundle: String
    static var current: Self {
        .init(protocolVersion: 2, build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown",
              bundle: Bundle.main.bundleIdentifier ?? "unknown")
    }
    func matches(build: String, provider: String) -> Bool {
        protocolVersion == 2 && self.build == build && bundle == provider
    }
}
/// Same-generation status and dashboard; no credentials, links or IPs.
struct OrbitTelemetryEnvelope: Codable {
    static let request = Data("orbit.snapshot.v2".utf8)
    static let hello = Data("orbit.hello.v2".utf8)
    static let echo = Data([0x4f])
    static let echoResponse = Data([0x52])
    let identity: OrbitIPCIdentity
    let code: String
    let status: OrbitTunnelStatus?
    let dashboard: OrbitDashboardTelemetry?
    func coherent(now: Date = Date()) -> Bool {
        guard code == "ready", let status, let dashboard,
              status.sessionIdentity == dashboard.session, status.activeProfileID == dashboard.profileID,
              status.recovering == dashboard.recovering, status.sampledAt == dashboard.sampledAt,
              (0...20).contains(now.timeIntervalSince(status.sampledAt)) else { return false }
        return true
    }
}
struct OrbitConnectionStamp: Equatable {
    let session: UUID
    let profile: UUID?
    let engine: String?
    let bridge: String
    let recovery: Int
    let recovering: Bool
    init?(_ status: OrbitTunnelStatus?) {
        guard let status, let session = status.sessionIdentity else { return nil }
        self.session = session; profile = status.activeProfileID; engine = status.activeEngine
        bridge = status.bridge; recovery = status.recoveryCount; recovering = status.recovering
    }
}
