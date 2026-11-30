import Foundation

final class OrbitTelemetryCache: @unchecked Sendable {
    private let lock = NSLock()
    private let identity: OrbitIPCIdentity
    init(identity: OrbitIPCIdentity = .current) { self.identity = identity }
    private var snapshot: Data?
    private var statusData: Data?
    private var dashboardData: Data?
    private var code = "inactive"
    private var lastRequest = Date.distantPast
    var recentlyRequested: Bool {
        lock.lock(); defer { lock.unlock() }
        return Date().timeIntervalSince(lastRequest) < 30
    }
    func invalidate(code: String) {
        lock.lock(); defer { lock.unlock() }
        self.code = code; snapshot = nil; statusData = nil; dashboardData = nil
    }
    func publish(status: OrbitTunnelStatus, dashboard: OrbitDashboardTelemetry) {
        let encoder = JSONEncoder()
        let envelope = OrbitTelemetryEnvelope(identity: identity, code: "ready", status: status, dashboard: dashboard)
        let a = try? encoder.encode(status), b = try? encoder.encode(dashboard), c = try? encoder.encode(envelope)
        lock.lock(); defer { lock.unlock() }
        guard let a, let b, let c else {
            code = "encode_error"; snapshot = nil; statusData = nil; dashboardData = nil; return
        }
        code = "ready"; statusData = a; dashboardData = b; snapshot = c
    }
    func reply(to request: Data) -> Data? {
        lock.lock(); defer { lock.unlock() }
        lastRequest = Date()
        if request == OrbitTelemetryEnvelope.hello { return try? JSONEncoder().encode(identity) }
        if request == OrbitTunnelStatus.request { return statusData }
        if request == OrbitDashboardTelemetry.request { return dashboardData }
        if request == OrbitTelemetryEnvelope.request, let snapshot { return snapshot }
        let replyCode = request == OrbitTelemetryEnvelope.request ? code : "unknown_command"
        return try? JSONEncoder().encode(OrbitTelemetryEnvelope(identity: identity, code: replyCode, status: nil, dashboard: nil))
    }
}
