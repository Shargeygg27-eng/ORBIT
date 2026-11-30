import Foundation
import CryptoKit

enum OrbitAppIntegrity {
    // Resource-only verification intentionally ignores re-signable executable and provisioning files.
    static func verify() -> Bool {
        guard let directory = Bundle.main.resourceURL,
              let data = try? Data(contentsOf: directory.appendingPathComponent("orbit-resource-integrity.json")),
              let expected = try? JSONDecoder().decode([String: String].self, from: data),
              ["OrbitEarthDay.jpg","OrbitEarthNight.jpg","geoip.dat","geosite.dat","orbit-geo-catalog.json"].allSatisfy({ expected[$0] != nil })
        else { return false }
        let allowed = Set(["OrbitEarthDay.jpg","OrbitEarthNight.jpg","OrbitCloudAlpha.png","geoip.dat","geosite.dat","orbit-geo-catalog.json"])
        return expected.allSatisfy { name, digest in
            allowed.contains(name) && (try? OrbitGeoManifest.digest(directory.appendingPathComponent(name))) == digest
        }
    }
}
