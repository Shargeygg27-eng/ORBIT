import Foundation

/// Implement in the host VPN client. Import must be atomic and must not reconnect implicitly.
@MainActor public protocol VPNProfileHost: AnyObject {
    func validate(_ snapshot: ConnectionSnapshot) async throws
    func importProfile(_ snapshot: ConnectionSnapshot) async throws
    func isActive(configID: Int) async throws -> Bool
    func reconnect(configID: Int) async throws
}
public enum HostSyncResult: Equatable, Sendable {
    case imported, reconnected, importedReconnectFailed
}
public enum HostSyncError: Error { case busy }
@MainActor public final class HostSyncCoordinator {
    private let host: VPNProfileHost
    private var busy = false
    public init(host: VPNProfileHost) { self.host = host }
    /// Reconnect only with explicit consent and only for the currently active profile.
    public func apply(_ snapshot: ConnectionSnapshot, reconnectAuthorized: Bool = false) async throws -> HostSyncResult {
        guard !busy else { throw HostSyncError.busy }
        busy = true
        defer { busy = false }
        try await host.validate(snapshot)
        try Task.checkCancellation()
        try await host.importProfile(snapshot)
        guard reconnectAuthorized else { return .imported }
        do {
            try Task.checkCancellation()
            guard try await host.isActive(configID: snapshot.configID) else { return .imported }
            try await host.reconnect(configID: snapshot.configID)
            return .reconnected
        } catch { return .importedReconnectFailed }
    }
}
