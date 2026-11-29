import XCTest
@testable import StealthSurfConnect
final class HostAdapterTests: XCTestCase {
    @MainActor func testImportOnly() async throws {
        var events: [String] = []
        let host = VPNHostAdapter(validate: { _ in events.append("validate") }, importProfile: { _ in events.append("import") }, isActive: { _ in events.append("active"); return true }, reconnect: { _ in events.append("restart") })
        let result = try await HostSyncCoordinator(host: host).apply(ConnectionSnapshot(configID: 1, connectionURL: "vless://test@example.org:443"))
        XCTAssertEqual(result, .imported)
        XCTAssertEqual(events, ["validate", "import"])
    }
}
