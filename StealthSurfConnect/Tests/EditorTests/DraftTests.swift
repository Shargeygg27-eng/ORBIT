import XCTest
@testable import StealthSurfConnect
final class DraftTests: XCTestCase {
    func testPreservesUnknownFieldsAndClearsServer() throws {
        var draft = try SettingsDraft(configID: 1, completeJSON: Data(#"{"location_id":1,"protocol":"vless","server_id":2,"extra":"keep"}"#.utf8))
        try draft.setLocation(3)
        let result = try XCTUnwrap(JSONSerialization.jsonObject(with: draft.reviewedPayload()) as? [String: Any])
        XCTAssertEqual(result["extra"] as? String, "keep")
        XCTAssertEqual(result["location_id"] as? Int, 3)
        XCTAssertNil(result["server_id"])
    }
    func testRejectsConflictingTransport() throws {
        var draft = try SettingsDraft(configID: 1, completeJSON: Data(#"{"location_id":1,"protocol":"vless"}"#.utf8))
        XCTAssertThrowsError(try draft.setTransport(xhttp: true, grpc: true))
    }
}
extension DraftTests {
    func testProtocolChangePreservesExtra() throws {
        var d = try SettingsDraft(configID: 1, completeJSON: Data(#"{"location_id":1,"protocol":"hysteria2","use_salamander":true,"server_id":2,"extra":"keep"}"#.utf8))
        try d.setProtocol("vless")
        let o = try XCTUnwrap(JSONSerialization.jsonObject(with: d.reviewedPayload()) as? [String: Any])
        XCTAssertEqual(o["extra"] as? String, "keep")
        XCTAssertEqual(o["use_salamander"] as? Bool, false)
        XCTAssertNil(o["server_id"])
        XCTAssertEqual(d.protocolName, "vless")
    }
}
