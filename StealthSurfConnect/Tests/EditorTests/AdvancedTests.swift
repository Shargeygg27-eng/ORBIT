import XCTest
@testable import StealthSurfConnect
final class AdvancedTests: XCTestCase {
    func testDNSPreservesUnknownFields() throws {
        var d = try SettingsDraft(configID: 1, completeJSON: Data(#"{"location_id":1,"protocol":"vless","unknown":42}"#.utf8))
        XCTAssertThrowsError(try d.setCustomDNS("http://example.org"))
        XCTAssertEqual(d.dnsPreset, "")
        try d.setCustomDNS("https://example.org/dns-query")
        let o = try XCTUnwrap(JSONSerialization.jsonObject(with: d.reviewedPayload()) as? [String: Any])
        XCTAssertEqual(o["unknown"] as? Int, 42)
        XCTAssertEqual(d.dnsPreset, "custom")
    }
    func testTransportGuards() throws {
        var d = try SettingsDraft(configID: 1, completeJSON: Data(#"{"location_id":1,"protocol":"vless"}"#.utf8))
        XCTAssertThrowsError(try d.setGRPCMultiMode(true))
        XCTAssertThrowsError(try d.setSalamander(true))
        try d.setTransport(xhttp: false, grpc: true)
        try d.setGRPCMultiMode(true)
        XCTAssertTrue(d.grpcMultiMode)
    }
}
