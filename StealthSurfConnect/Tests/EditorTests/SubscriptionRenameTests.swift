import XCTest
@testable import StealthSurfConnect
final class SubscriptionRenameTests: XCTestCase {
 func testRename() throws { XCTAssertEqual(try JSONDecoder().decode([String:String].self, from: SubscriptionDraft.renamePayload("  Orbit  ")), ["title":"Orbit"]) }
 func testInvalidRename() { XCTAssertThrowsError(try SubscriptionDraft.renamePayload("   ")); XCTAssertThrowsError(try SubscriptionDraft.renamePayload(String(repeating:"a",count:65))) }
}
