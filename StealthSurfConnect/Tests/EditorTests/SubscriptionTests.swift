import XCTest
@testable import StealthSurfConnect
final class SubscriptionTests: XCTestCase {
 func testCreate() throws {
  let data = try SubscriptionDraft.createPayload(title: " Test ", configIDs: [42, 17])
  let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String:Any])
  XCTAssertEqual(obj["title"] as? String, "Test")
  let items = try XCTUnwrap(obj["items"] as? [[String:Any]])
  XCTAssertEqual(items.first?["item_reference_id"] as? Int, 42)
  XCTAssertEqual(items.first?["item_type"] as? String, "user_config")
 }
 func testInvalidCreate() { XCTAssertThrowsError(try SubscriptionDraft.createPayload(title: "x", configIDs: [1,1])); XCTAssertThrowsError(try SubscriptionDraft.createPayload(title: "", configIDs: [1])) }
 func testOrder() throws { let data = try SubscriptionDraft.orderPayload(current: [1,2], proposed: [2,1]); XCTAssertEqual(try JSONDecoder().decode([String:[Int]].self, from:data)["item_ids"], [2,1]); XCTAssertThrowsError(try SubscriptionDraft.orderPayload(current:[1,2], proposed:[1,3])) }
}
