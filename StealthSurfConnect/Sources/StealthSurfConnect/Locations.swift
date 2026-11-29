import Foundation
public struct VPNLocation: Decodable, Identifiable, Sendable {
 public let id: Int
 public let code: String
 public let title: String
 public let is_active: Bool
 public var displayName: String { "\(title) · \(code)" }
}
extension Client {
 public func locationCatalog() async throws -> [VPNLocation] {
  try JSONDecoder().decode(ResultEnvelope<[VPNLocation]>.self, from: await locations()).data
 }
}
