import Foundation
@main struct TelemetryChecks {
    static func main() throws {
        let now = Date(), session = UUID(), profile = UUID()
        let identity = OrbitIPCIdentity(protocolVersion: 2, build: "18", bundle: "test.tunnel")
        var state = OrbitTunnelStatus(version: "test", bridge: "Outline", bridgeConnected: true, engineRunning: true,
            dnsMode: "plain", quietLogs: true, hasDirectRules: true, mtu: 1400, sampledAt: now, startedAt: now,
            recovering: false, recoveryCount: 0, lastRecovery: nil, activeProfileID: profile, failoverCount: 0, remainingAlternatives: 0)
        state.sessionIdentity = session
        state.activeEngine = "Xray"
        let dashboard = OrbitDashboardTelemetry(session: session, sampledAt: now, startedAt: now, profileID: profile,
            recovering: false, memoryBytes: 123, peakBytes: 123, probeID: UUID(), tcpState: "measured", tcpMilliseconds: 12, sentBytes: 4, receivedBytes: 7)
        let cache = OrbitTelemetryCache(identity: identity)
        func snapshot() throws -> OrbitTelemetryEnvelope {
            try JSONDecoder().decode(OrbitTelemetryEnvelope.self, from: cache.reply(to: OrbitTelemetryEnvelope.request)!)
        }
        let hello = try JSONDecoder().decode(OrbitIPCIdentity.self, from: cache.reply(to: OrbitTelemetryEnvelope.hello)!)
        precondition(hello == identity)
        let inactive = try snapshot()
        precondition(inactive.code == "inactive" && !inactive.coherent(now: now))
        cache.publish(status: state, dashboard: dashboard)
        let decoded = try snapshot()
        precondition(decoded.coherent(now: now))
        precondition(decoded.identity.matches(build: "18", provider: "test.tunnel"))
        precondition(!decoded.identity.matches(build: "17", provider: "test.tunnel"))
        precondition(!decoded.identity.matches(build: "18", provider: "other.tunnel"))
        precondition(!decoded.coherent(now: now.addingTimeInterval(21)))
        let legacy = try JSONDecoder().decode(OrbitDashboardTelemetry.self, from: cache.reply(to: OrbitDashboardTelemetry.request)!)
        precondition(legacy == dashboard)
        cache.invalidate(code: "recovering")
        let recovering = try snapshot()
        precondition(recovering.code == "recovering" && !recovering.coherent(now: now))
        precondition(cache.reply(to: OrbitDashboardTelemetry.request) == nil)
        let unknown = try JSONDecoder().decode(OrbitTelemetryEnvelope.self, from: cache.reply(to: Data("unknown".utf8))!)
        precondition(unknown.code == "unknown_command")
        state.sessionIdentity = UUID()
        precondition(!OrbitTelemetryEnvelope(identity: identity, code: "ready", status: state, dashboard: dashboard).coherent(now: now))
        precondition(OrbitTCPProbe.endpoint("vless://test@example.org:443?type=tcp")?.port == 443)
        precondition(OrbitTCPProbe.endpoint("hy2://test@example.org:443") == nil)
        precondition(OrbitTCPProbe.endpoint("vless://test@example.org:443?type=quic") == nil)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let file = OrbitSharedTelemetry(url:root.appendingPathComponent("snapshot.json"),session:session)
        let valid = OrbitTelemetryEnvelope(identity:identity,code:"ready",status:decoded.status,dashboard:dashboard)
        try JSONEncoder().encode(valid).write(to:file.url)
        precondition(file.read(build:"18",provider:"test.tunnel",now:now) != nil)
        precondition(file.read(build:"19",provider:"test.tunnel",now:now) == nil)
        precondition(file.read(build:"18",provider:"test.tunnel",now:now.addingTimeInterval(21)) == nil)
        let wrong = OrbitSharedTelemetry(url:file.url,session:UUID())
        precondition(wrong.read(build:"18",provider:"test.tunnel",now:now) == nil)
        file.clear()
        precondition(file.read(build:"18",provider:"test.tunnel",now:now) == nil)
        print("Telemetry protocol, reply cache, identity, freshness, endpoint and shared-file checks passed")
    }
}
