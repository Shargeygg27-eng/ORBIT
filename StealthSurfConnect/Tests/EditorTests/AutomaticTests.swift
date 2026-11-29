import XCTest
@testable import StealthSurfConnect
final class AutomaticTests: XCTestCase {
 func testIncompleteFails() throws {
  let c = try JSONDecoder().decode(VPNConfig.self,from:Data(#"{"id":1,"location_id":2,"protocol":"vless"}"#.utf8))
  XCTAssertThrowsError(try SettingsDraft.automatic(c))
 }
 func testMapping() throws {
  let keys = ["is_warp_enabled","is_reality_disabled","is_sni_changed","is_sni_disabled","is_family_filter_enabled","is_block_bittorrent","is_pass_all_traffic_through_vpn","is_xhttp_enabled","is_grpc_enabled","is_grpc_multi_enabled","is_fingerprint_randomized","is_loopbacks_enabled"]
  var x: [String:Any] = Dictionary(uniqueKeysWithValues:keys.map{($0,false as Any)})
  x["is_warp_enabled"] = true; x["dns_preset"] = NSNull(); x["xray_config"] = [String:Any]()
  let c = try JSONDecoder().decode(VPNConfig.self,from:JSONSerialization.data(withJSONObject:["id":1,"location_id":2,"protocol":"vless","is_extended_settings_enabled":true,"xray_config":String(decoding:try JSONSerialization.data(withJSONObject:x),as:UTF8.self)]))
  let d = try SettingsDraft.automatic(c)
  let o = try XCTUnwrap(JSONSerialization.jsonObject(with:d.reviewedPayload()) as? [String:Any]); XCTAssertEqual(o["use_warp"] as? Bool,true)
 }
}
