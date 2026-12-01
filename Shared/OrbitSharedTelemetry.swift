import Foundation

/// Optional Apple-authorized App Group only. No new entitlement is requested by
/// the sideload build. Never use a group belonging to another application.
struct OrbitSharedTelemetry {
    static let groupOption = "orbitTelemetryGroup"
    static let sessionOption = "orbitTelemetrySession"
    static let groupKey = "orbit.telemetry.group.v1"
    static let sessionKey = "orbit.telemetry.session.v1"
    let url: URL
    let session: UUID
    static func groupName(appID: String) -> String { "group." + appID }
    static func open(group: String, session: UUID) -> Self? {
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        return .init(url: root.appendingPathComponent("orbit-telemetry-" + session.uuidString + ".json"), session: session)
    }
    func write(_ data: Data) {
        guard data.count <= 64*1024 else { return }
        try? data.write(to:url, options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
    }
    func read(build: String, provider: String, now: Date = Date()) -> OrbitTelemetryEnvelope? {
        guard let size = try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize,
              size > 0, size <= 64*1024, let data = try? Data(contentsOf:url), data.count <= 64*1024,
              let reply = try? JSONDecoder().decode(OrbitTelemetryEnvelope.self,from:data),
              reply.identity.matches(build:build,provider:provider), reply.coherent(now:now),
              reply.status?.sessionIdentity == session, reply.dashboard?.session == session else { return nil }
        return reply
    }
    func clear() { try? FileManager.default.removeItem(at:url) }
}
