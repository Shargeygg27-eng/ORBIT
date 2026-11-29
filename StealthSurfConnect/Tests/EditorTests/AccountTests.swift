import XCTest
@testable import StealthSurfConnect
final class AccountTests: XCTestCase {
 func testBalance() throws {
 let value = try JSONDecoder().decode(AccountBalance.self, from: Data(#"{"balance":12.34,"referral_balance":0}"#.utf8))
 XCTAssertEqual(value.balance, Decimal(string:"12.34"))
 }
 func testTrafficPrecision() throws {
 let value = try JSONDecoder().decode(AccountTraffic.self, from: Data(#"{"total_bytes":"999999999999999999999999999","complete":false,"points":[]}"#.utf8))
 XCTAssertEqual(value.total_bytes,"999999999999999999999999999"); XCTAssertFalse(value.complete)
 }
 func testRange() throws {
 XCTAssertThrowsError(try Client.trafficQuery(from: 2,to:1)); XCTAssertThrowsError(try Client.trafficQuery(from:0,to:180*86400+1)); XCTAssertEqual(try Client.trafficQuery(from:0,to:1).count,4)
 }
}
