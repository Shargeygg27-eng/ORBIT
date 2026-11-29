import Foundation
import Combine

@MainActor final class NetworkMetrics: ObservableObject {
    @Published var ip = "—"
    @Published var latency = "—"
    @Published var speed = "—"
    @Published var busy = false
    @Published var message = ""
    func measure() async {
        guard !busy else { return }; busy = true; defer { busy = false }
        ip = "—"; latency = "—"; speed = "—"; message = ""
        let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForResource = 20; config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config); defer { session.finishTasksAndInvalidate() }
        do {
            let start = Date(); let (data, response) = try await session.data(from: URL(string: "https://api64.ipify.org?format=json")!)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, let obj = try JSONSerialization.jsonObject(with: data) as? [String: String], let address = obj["ip"] else { throw URLError(.badServerResponse) }
            ip = address; latency = "\(Int(Date().timeIntervalSince(start) * 1000)) ms"
        } catch { message = "IP / HTTP latency unavailable" }
        do {
            let start = Date(); let (data, response) = try await session.data(from: URL(string: "https://speed.cloudflare.com/__down?bytes=5000000")!)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, !data.isEmpty else { throw URLError(.badServerResponse) }
            speed = String(format: "%.1f Mbps", Double(data.count) * 8 / max(Date().timeIntervalSince(start), 0.001) / 1_000_000)
        } catch { message += " Download test unavailable" }
    }
}
