import Foundation

private final class OrbitSubscriptionRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        // Never forward credential-bearing subscription URLs across redirects.
        completionHandler(nil)
    }
}
enum OrbitSubscriptionDownload {
    static func fetch(_ raw: String) async throws -> [String] {
        let url = try OrbitSubscriptionRules.url(raw)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config, delegate: OrbitSubscriptionRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              http.url?.scheme == "https", http.expectedContentLength <= Int64(OrbitProfile.maxBytes) else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < OrbitProfile.maxBytes else { throw OrbitProfile.Failure.tooLarge }
            data.append(byte)
        }
        guard let text = String(data: data, encoding: .utf8) else { throw OrbitProfile.Failure.invalid }
        return try OrbitSubscriptionRules.entries(text)
    }
}
struct OrbitSubscriptionPreview: Identifiable {
    let id = UUID()
    let source: OrbitSubscriptionSource
    let oldLinks: [String]
    let links: [String]
    var diff: (added: Int, removed: Int, unchanged: Int) { OrbitSubscriptionRules.diff(previous: oldLinks, incoming: links) }
}
