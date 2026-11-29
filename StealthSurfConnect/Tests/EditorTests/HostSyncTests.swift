import XCTest
@testable import StealthSurfConnect
@MainActor private final class MockHost: VPNProfileHost {
    var calls: [String] = []; var active = true; var fail = false
    func validate(_ snapshot: ConnectionSnapshot) async throws { calls.append("validate") }
    func importProfile(_ snapshot: ConnectionSnapshot) async throws { calls.append("import") }
    func isActive(configID: Int) async throws -> Bool { calls.append("active"); return active }
    func reconnect(configID: Int) async throws { calls.append("reconnect"); if fail { throw APIError.invalidResponse } }
}
final class HostSyncTests: XCTestCase {
    @MainActor func testNoConsent() async throws { let h = MockHost(); let r = try await HostSyncCoordinator(host:h).apply(snapshot()); XCTAssertEqual(r,.imported); XCTAssertEqual(h.calls,["validate","import"]) }
    @MainActor func testActive() async throws { let h = MockHost(); let r = try await HostSyncCoordinator(host:h).apply(snapshot(), reconnectAuthorized:true); XCTAssertEqual(r,.reconnected); XCTAssertEqual(h.calls,["validate","import","active","reconnect"]) }
    @MainActor func testInactive() async throws { let h = MockHost(); h.active = false; let r = try await HostSyncCoordinator(host:h).apply(snapshot(), reconnectAuthorized:true); XCTAssertEqual(r,.imported); XCTAssertFalse(h.calls.contains("reconnect")) }
    @MainActor func testFailure() async throws { let h = MockHost(); h.fail = true; let r = try await HostSyncCoordinator(host:h).apply(snapshot(), reconnectAuthorized:true); XCTAssertEqual(r,.importedReconnectFailed) }
    private func snapshot() throws -> ConnectionSnapshot { try ConnectionSnapshot(configID:1,connectionURL:"vless://test@example.org:443") }
}
