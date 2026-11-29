import XCTest
@testable import StealthSurfConnect
final class LocationTests: XCTestCase {
 func testCatalog() throws {
 let data = Data(#"{"data":[{"id":2,"code":"DE","title":"Germany","is_active":true},{"id":3,"code":"FI","title":"Finland","is_active":false}]}"#.utf8)
 let result = try JSONDecoder().decode(ResultEnvelope<[VPNLocation]>.self, from: data).data
 XCTAssertEqual(result.filter { $0.is_active }.map(\.displayName), ["Germany · DE"])
 }
}
