import XCTest
@testable import StealthSurfConnect
final class SecurityTests: XCTestCase {
 func testRejectsUnsafePaths() {
  for path in ["@evil.example/a", "//evil.example", "/../profile", "/%2e%2e/profile", "/profile?x=1", "/profile#x", "/profile\n"] { XCTAssertThrowsError(try Client.endpoint(path), path) }
 }
 func testQueryCannotChangeOrigin() throws {
  let url = try Client.endpoint("/configs/1/XrayConfig", query:[.init(name:"q",value:"https://evil.example/?x=1&y=2")])
  XCTAssertEqual(url.host,"api.stealthsurf.net"); XCTAssertEqual(url.scheme,"https")
  XCTAssertEqual(URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first?.value,"https://evil.example/?x=1&y=2")
 }
}
