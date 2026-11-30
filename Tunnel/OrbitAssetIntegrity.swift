import Foundation
import CryptoKit

enum OrbitAssetIntegrity {
    // Pinned hashes for the same geodata already checked by the build pipeline.
    private static let expected = ["geoip": "eedb24b3b9fcba27e06b92c0428dab90d9496083091ae4cf39e11387fd99d0e2",
                                   "geosite": "b48730b86bba8e04b62a89f9a91cc31f58224d6e9f54c0f957fb726b6c0d9a43"]
    static func verify() throws {
        for (name, digest) in expected {
            guard let url = Bundle.main.url(forResource: name, withExtension: "dat") else { throw TunnelFailure.invalidConfig }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var hash = SHA256()
            while let chunk = try handle.read(upToCount: 128 * 1024), !chunk.isEmpty { hash.update(data: chunk) }
            let actual = hash.finalize().map { String(format: "%02x", $0) }.joined()
            guard actual == digest else { throw TunnelFailure.invalidConfig }
        }
    }
}
