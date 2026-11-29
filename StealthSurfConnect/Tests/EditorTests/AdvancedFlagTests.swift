import XCTest
@testable import StealthSurfConnect
final class AdvancedFlagTests: XCTestCase {
 func testPreservesOtherFields() throws {
  var d = try SettingsDraft(configID: 1, completeJSON: Data(#"{"location_id":2,"protocol":"vless","use_warp":false,"disable_reality":false,"extra":"keep"}"#.utf8))
  try d.setAdvanced(.warp, enabled: true)
  let o = try XCTUnwrap(JSONSerialization.jsonObject(with:d.reviewedPayload()) as? [String:Any])
  XCTAssertEqual(o["use_warp"] as? Bool,true); XCTAssertEqual(o["disable_reality"] as? Bool,false); XCTAssertEqual(o["extra"] as? String,"keep")
 }
 func testUnknownBlocked() throws {
  var d = try SettingsDraft(configID:1,completeJSON:Data(#"{"location_id":2,"protocol":"vless"}"#.utf8))
  XCTAssertNil(d.advancedValue(.warp)); XCTAssertThrowsError(try d.setAdvanced(.warp,enabled:true))
 }
}
