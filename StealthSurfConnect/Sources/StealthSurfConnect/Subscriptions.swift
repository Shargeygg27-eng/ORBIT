import Foundation

public struct SubscriptionSummary: Decodable, Identifiable, Sendable {
 public let id: Int
 public let title: String
 public let items_count: Int
}
public struct SubscriptionItem: Codable, Equatable, Sendable {
 public let item_type: String
 public let item_reference_id: Int
 public let item_index: Int?
 public init(configID: Int) { item_type = "user_config"; item_reference_id = configID; item_index = nil }
}
public struct SubscriptionDetail: Decodable, Sendable {
 public let id: Int
 public let title: String
 public let items: [Item]
 public struct Item: Decodable, Identifiable, Sendable {
  public let id: Int
  public let item_type: String
  public let item_reference_id: Int
  public let item_index: Int?
  public let position: Int
  public let resolved_title: String?
 }
}
public enum SubscriptionDraft {
 public static func createPayload(title: String, configIDs: [Int]) throws -> Data {
  let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
  guard (1...64).contains(title.count), (1...50).contains(configIDs.count), configIDs.allSatisfy({$0 > 0}), Set(configIDs).count == configIDs.count else { throw APIError.invalidSettings }
  struct Body: Encodable { let title: String; let items: [SubscriptionItem] }
  return try JSONEncoder().encode(Body(title: title, items: configIDs.map(SubscriptionItem.init(configID:))))
 }
 public static func orderPayload(current: [Int], proposed: [Int]) throws -> Data {
  guard (1...50).contains(current.count), current.count == proposed.count, Set(current).count == current.count, Set(current) == Set(proposed), proposed.allSatisfy({$0 > 0}) else { throw APIError.invalidSettings }
  return try JSONEncoder().encode(["item_ids": proposed])
 }
}
extension Client {
 public func subscriptions() async throws -> [SubscriptionSummary] {
  try JSONDecoder().decode(ResultEnvelope<[SubscriptionSummary]>.self, from: await request("/profile/custom-subscriptions")).data
 }
 public func subscription(id: Int) async throws -> SubscriptionDetail {
  guard id > 0 else { throw APIError.invalidSettings }
  return try JSONDecoder().decode(ResultEnvelope<SubscriptionDetail>.self, from: await request("/profile/custom-subscriptions/\(id)")).data
 }
 public func createSubscription(title: String, configIDs: [Int], confirmed: Bool = false) async throws -> SubscriptionDetail {
  guard confirmed else { throw APIError.confirmationRequired }
  let body = try SubscriptionDraft.createPayload(title: title, configIDs: configIDs)
  return try JSONDecoder().decode(ResultEnvelope<SubscriptionDetail>.self, from: await request("/profile/custom-subscriptions", method: "POST", body: body)).data
 }
 public func reorderSubscription(id: Int, itemIDs: [Int], confirmed: Bool = false) async throws -> SubscriptionDetail {
  guard confirmed else { throw APIError.confirmationRequired }
  let current = try await subscription(id: id)
  let body = try SubscriptionDraft.orderPayload(current: current.items.map(\.id), proposed: itemIDs)
  return try JSONDecoder().decode(ResultEnvelope<SubscriptionDetail>.self, from: await request("/profile/custom-subscriptions/\(id)/items/order", method: "PATCH", body: body)).data
 }
}

extension SubscriptionDraft {
 public static func renamePayload(_ title: String) throws -> Data {
  let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
  guard (1...64).contains(value.count) else { throw APIError.invalidSettings }
  return try JSONEncoder().encode(["title": value])
 }
}
extension Client {
 public func renameSubscription(id: Int, title: String, confirmed: Bool = false) async throws -> SubscriptionSummary {
  guard confirmed else { throw APIError.confirmationRequired }
  guard id > 0 else { throw APIError.invalidSettings }
  return try JSONDecoder().decode(ResultEnvelope<SubscriptionSummary>.self, from: await request("/profile/custom-subscriptions/\(id)/title", method: "PATCH", body: SubscriptionDraft.renamePayload(title))).data
 }
 public func deleteSubscription(id: Int, confirmed: Bool = false) async throws {
  guard confirmed else { throw APIError.confirmationRequired }
  guard id > 0 else { throw APIError.invalidSettings }
  let result = try JSONDecoder().decode(ResultEnvelope<Bool>.self, from: await request("/profile/custom-subscriptions/\(id)", method: "DELETE"))
  guard result.data else { throw APIError.invalidResponse }
 }
}
