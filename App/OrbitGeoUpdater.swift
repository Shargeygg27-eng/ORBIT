import Foundation

final class OrbitGeoRedirectPolicy: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    static func allows(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return ["github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com", "github-releases.githubusercontent.com"].contains(host)
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(Self.allows(request.url) ? request : nil)
    }
}
@MainActor enum OrbitGeoUpdater {
    static func perform(send: (OrbitGeoCommand) async throws -> Void) async throws {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 120
        config.urlCache = nil
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config, delegate: OrbitGeoRedirectPolicy(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let id = UUID()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func valid(_ response: URLResponse) -> Bool {
            guard let http = response as? HTTPURLResponse else { return false }
            return http.statusCode == 200 && OrbitGeoRedirectPolicy.allows(http.url)
        }
        func fetch(_ base: String, remote: String, name: String) async throws -> (String, Int) {
            guard let checksumURL = URL(string: base + remote + ".sha256sum"), let assetURL = URL(string: base + remote) else { throw OrbitGeoError.invalid }
            let (checksum, response) = try await session.data(from: checksumURL)
            guard valid(response), checksum.count < 4096,
                  let hash = String(data: checksum, encoding: .utf8)?.split(whereSeparator: { $0.isWhitespace }).first.map(String.init),
                  hash.count == 64 else { throw OrbitGeoError.download }
            let (temp, fileResponse) = try await session.download(from: assetURL)
            guard valid(fileResponse) else { throw OrbitGeoError.download }
            let file = root.appendingPathComponent(name)
            try FileManager.default.moveItem(at: temp, to: file)
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard (1...OrbitGeoManifest.maxFile).contains(size), try OrbitGeoManifest.digest(file) == hash.lowercased() else { throw OrbitGeoError.invalid }
            return (hash.lowercased(), size)
        }
        let ip = try await fetch("https://github.com/v2fly/geoip/releases/latest/download/", remote: "geoip.dat", name: "geoip.dat")
        let site = try await fetch("https://github.com/v2fly/domain-list-community/releases/latest/download/", remote: "dlc.dat", name: "geosite.dat")
        let m = OrbitGeoManifest(id: id, ipHash: ip.0, siteHash: site.0, ipSize: ip.1, siteSize: site.1, created: Date())
        try m.verify(root)
        do {
            try await send(.init(kind: .begin, id: id, manifest: m))
            for name in ["geoip.dat","geosite.dat"] {
                let handle = try FileHandle(forReadingFrom: root.appendingPathComponent(name))
                defer { try? handle.close() }
                var offset = 0
                while let data = try handle.read(upToCount: 24 * 1024), !data.isEmpty {
                    try Task.checkCancellation()
                    try await send(.init(kind: .chunk, id: id, name: name, offset: offset, bytes: data))
                    offset += data.count
                }
            }
            try await send(.init(kind: .finish, id: id))
        } catch {
            try? await send(.init(kind: .abort, id: id))
            throw error
        }
    }
}
