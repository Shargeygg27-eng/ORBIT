import XCTest
@testable import StealthSurfConnect
final class RoutingTests: XCTestCase {
 let sample = #"{"outbounds":[{"tag":"direct"}],"routing":{"rules":[{"type":"field","domain":["example.org"],"balancerTag":"pool"}],"balancers":[{"tag":"pool","selector":["proxy"],"strategy":{"type":"random","settings":{"x":1}}}]},"extra":42}"#
 func testTargetPreservesFields() throws { var d = try RoutingDraft(json: sample); try d.setTarget(at: 0, tag: "direct"); XCTAssertNil(d.rules[0]["balancerTag"]); XCTAssertEqual(d.rules[0]["domain"] as? [String], ["example.org"]); XCTAssertTrue(try d.json().contains("\"extra\":42")) }
 func testInvalidTarget() throws { var d = try RoutingDraft(json: sample); XCTAssertThrowsError(try d.setTarget(at: 0, tag: "missing")) }
 func testStrategy() throws { var d = try RoutingDraft(json: sample); try d.setStrategy(at: 0, type: "leastPing"); XCTAssertTrue(try d.json().contains("leastPing")); XCTAssertTrue(try d.json().contains("\"x\":1")) }
 func testAddAndMove() throws { var d = try RoutingDraft(json: sample); try d.addDomainRule(domains: [" domain:test.org "], tag: "direct"); try d.moveRule(from: 1, to: 0); XCTAssertEqual(d.rules[0]["domain"] as? [String], ["domain:test.org"]); XCTAssertEqual(d.rules[1]["balancerTag"] as? String, "pool") }
 func testRemove() throws { var d = try RoutingDraft(json: sample); try d.removeRule(at: 0); XCTAssertTrue(d.rules.isEmpty); XCTAssertTrue(try d.json().contains("extra")); XCTAssertThrowsError(try d.removeRule(at: 0)) }
 func testInvalidAddAndMove() throws { var d = try RoutingDraft(json: sample); XCTAssertThrowsError(try d.addDomainRule(domains: [" "], tag: "direct")); XCTAssertThrowsError(try d.addDomainRule(domains: ["test"], tag: "unknown")); XCTAssertThrowsError(try d.moveRule(from: 0, to: 2)); XCTAssertEqual(d.rules.count, 1) }
}
