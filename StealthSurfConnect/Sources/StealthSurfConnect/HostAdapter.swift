import Foundation

/// Connects the host's existing profile operations without exposing credentials.
@MainActor public final class VPNHostAdapter: VPNProfileHost {
    private let validator: (ConnectionSnapshot) async throws -> Void
    private let importer: (ConnectionSnapshot) async throws -> Void
    private let active: (Int) async throws -> Bool
    private let restart: (Int) async throws -> Void
    public init(validate: @escaping (ConnectionSnapshot) async throws -> Void,
                importProfile: @escaping (ConnectionSnapshot) async throws -> Void,
                isActive: @escaping (Int) async throws -> Bool,
                reconnect: @escaping (Int) async throws -> Void) {
        validator = validate; importer = importProfile; active = isActive; restart = reconnect
    }
    public func validate(_ snapshot: ConnectionSnapshot) async throws { try await validator(snapshot) }
    public func importProfile(_ snapshot: ConnectionSnapshot) async throws { try await importer(snapshot) }
    public func isActive(configID: Int) async throws -> Bool { try await active(configID) }
    public func reconnect(configID: Int) async throws { try await restart(configID) }
}
