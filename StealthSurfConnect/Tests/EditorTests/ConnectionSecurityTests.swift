import XCTest
@testable import StealthSurfConnect
final class ConnectionSecurityTests: XCTestCase {
    func testRejectsNonVPNLinks() {
        for link in ["https://example.org/profile", "file:///tmp/config", "javascript://payload", "data://payload"] {
            XCTAssertThrowsError(try ConnectionSnapshot(configID: 1, connectionURL: link))
        }
    }
    func testRejectsControlCharacters() {
        XCTAssertThrowsError(try ConnectionSnapshot(configID: 1, connectionURL: "vless://test\u{0000}@example.org"))
    }
    func testAcceptsKnownSchemes() throws {
        for scheme in ["vless", "trojan", "hysteria2", "awg", "VLESS"] {
            XCTAssertNoThrow(try ConnectionSnapshot(configID: 1, connectionURL: "\(scheme)://test@example.org:443"))
        }
    }
}
