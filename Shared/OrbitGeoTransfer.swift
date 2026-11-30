import Foundation
import CryptoKit

struct OrbitGeoManifest: Codable {
    let id: UUID
    let ipHash: String
    let siteHash: String
    let ipSize: Int
    let siteSize: Int
    let created: Date
    static let maxFile = 64 * 1024 * 1024
    func valid() -> Bool {
        [ipHash, siteHash].allSatisfy { $0.count == 64 && $0.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } }
        && (1...Self.maxFile).contains(ipSize) && (1...Self.maxFile).contains(siteSize)
    }
    static func digest(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 128 * 1024), !chunk.isEmpty { hash.update(data: chunk) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
    func verify(_ directory: URL) throws {
        guard valid() else { throw OrbitGeoError.invalid }
        for (name, expected, size) in [("geoip.dat", ipHash, ipSize), ("geosite.dat", siteHash, siteSize)] {
            let url = directory.appendingPathComponent(name)
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values.isRegularFile == true, values.fileSize == size, try Self.digest(url) == expected else { throw OrbitGeoError.invalid }
        }
    }
}
enum OrbitGeoError: Error { case invalid, disconnected, refused, download }
struct OrbitGeoCommand: Codable {
    static let prefix = Data("orbit.geo.v1:".utf8)
    enum Kind: String, Codable { case begin, chunk, finish, abort, reset }
    let kind: Kind
    let id: UUID
    var manifest: OrbitGeoManifest? = nil
    var name: String? = nil
    var offset: Int? = nil
    var bytes: Data? = nil
    func encoded() throws -> Data { Self.prefix + (try JSONEncoder().encode(self)) }
    static func decode(_ data: Data) throws -> Self {
        guard data.starts(with: prefix), data.count <= 48 * 1024 else { throw OrbitGeoError.invalid }
        return try JSONDecoder().decode(Self.self, from: data.dropFirst(prefix.count))
    }
}
