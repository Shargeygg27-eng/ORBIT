import XCTest
@testable import StealthSurfConnect
final class SyncTests: XCTestCase {
 func testSnapshot() throws { let configs = try JSONDecoder().decode([VPNConfig].self, from: Data(#"[{"id":1,"protocol":"vless","location_id":2,"connection_url":"vless://test@example.org:443"}]"#.utf8)); XCTAssertEqual(try ConnectionSync.snapshot(id: 1, configs: configs).connectionURL, "vless://test@example.org:443"); XCTAssertThrowsError(try ConnectionSync.snapshot(id: 2, configs: configs)) }
 func testInvalid() { XCTAssertThrowsError(try ConnectionSnapshot(configID: 0, connectionURL: "vless://test")); XCTAssertThrowsError(try ConnectionSnapshot(configID: 1, connectionURL: "invalid")) }
}
