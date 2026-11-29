import XCTest
@testable import StealthSurfConnect
final class EditorTests: XCTestCase {
 func testXrayString() throws { let json = "{\"routing\":{}}"; let body = try ConfigurationEditor.xrayBody(json: json); let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String]); XCTAssertEqual(obj["xray_config"], json) }
 func testInvalidXray() { XCTAssertThrowsError(try ConfigurationEditor.xrayBody(json: "[]")) }
 func testConflictingTransport() { XCTAssertThrowsError(try ConfigurationEditor.validateSettings(Data(#"{"location_id":1,"protocol":"vless","use_xhttp":true,"use_grpc":true}"#.utf8))) }
 func testDNS() { XCTAssertThrowsError(try ConfigurationEditor.validateSettings(Data(#"{"location_id":1,"protocol":"vless","dns_preset":"custom","custom_dns_url":"http://example.com"}"#.utf8))) }
 func testValid() throws { try ConfigurationEditor.validateSettings(Data(#"{"location_id":1,"protocol":"vless","dns_preset":"custom","custom_dns_url":"https://example.com/dns-query"}"#.utf8)) }
}
extension EditorTests {
 func testAWGBody() throws { let body = try AWGEditor.body(version:"3.1",parameters:Data(#"{"mtu":1280}"#.utf8)); let obj = try XCTUnwrap(JSONSerialization.jsonObject(with:body) as? [String:Any]); XCTAssertEqual(obj["protocol_version"] as? String,"3.1"); XCTAssertEqual((obj["awg_params"] as? [String:Int])?["mtu"],1280) }
 func testAWGInvalidMTU() { XCTAssertThrowsError(try AWGEditor.body(version:"2.0",parameters:Data(#"{"mtu":100}"#.utf8))) }
 func testAWGInvalidVersion() { XCTAssertThrowsError(try AWGEditor.body(version:"4",parameters:Data(#"{"mtu":1280}"#.utf8))) }
}
