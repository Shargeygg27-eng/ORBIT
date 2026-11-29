import Foundation
public struct AccountBalance: Decodable, Sendable {
 public let balance: Decimal
 public let referral_balance: Decimal
}
public struct MonthlySpend: Decodable, Sendable {
 public let total: Decimal
 public let currency: String
 public let has_active_renewals: Bool
}
public struct AccountTraffic: Decodable, Sendable {
 public let total_bytes: String
 public let complete: Bool
 public let accounted_from: Int?
 public let last_collected_at: Int?
 public let points: [Point]
 public struct Point: Decodable, Sendable { public let start: Int; public let total_bytes: String }
}
extension Client {
 public func accountBalance() async throws -> AccountBalance {
  try JSONDecoder().decode(ResultEnvelope<AccountBalance>.self, from: await profile()).data
 }
 public func monthlySpend() async throws -> MonthlySpend {
  try JSONDecoder().decode(ResultEnvelope<MonthlySpend>.self, from: await request("/profile/balance/monthly-spend")).data
 }
 static func trafficQuery(from: Int, to: Int) throws -> [URLQueryItem] {
  guard from >= 0, to >= from, to <= 4294967295, to-from <= 180*86400 else { throw APIError.invalidSettings }
  return [.init(name:"from",value:String(from)), .init(name:"to",value:String(to)), .init(name:"group_by",value:"day"), .init(name:"scope_type",value:"account")]
 }
 public func accountTraffic(from: Int, to: Int) async throws -> AccountTraffic {
  try JSONDecoder().decode(ResultEnvelope<AccountTraffic>.self, from: await request("/traffic",query: Self.trafficQuery(from:from,to:to))).data
 }
}
