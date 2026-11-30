import Foundation

/// A bounded snapshot of explicitly permitted alternative profiles for this session.
struct OrbitFailoverPlan: Codable {
    static let optionKey = "orbitFailoverPlan"
    struct Candidate: Codable, Equatable {
        let id: UUID
        let link: String
    }
    let primaryID: UUID
    let alternatives: [Candidate]
    func validated(primary: String) throws -> Self {
        guard alternatives.count <= 2 else { throw OrbitProfile.Failure.invalid }
        var ids: Set<UUID> = [primaryID]
        var links: Set<String> = [primary]
        for candidate in alternatives {
            guard ids.insert(candidate.id).inserted, links.insert(candidate.link).inserted,
                  try OrbitProfile.single(candidate.link) == candidate.link else { throw OrbitProfile.Failure.invalid }
        }
        return self
    }
    static func decode(_ data: Data?, primary: String) throws -> Self? {
        guard let data else { return nil }
        guard data.count <= 4_100_000 else { throw OrbitProfile.Failure.tooLarge }
        return try JSONDecoder().decode(Self.self, from: data).validated(primary: primary)
    }
}
