import Foundation
import Combine

@MainActor final class NetworkMetrics: ObservableObject {
    @Published var ip = "—"
    @Published var latency = "—"
    @Published var speed = "—"
    @Published var busy = false
    @Published var message = ""
    @Published var measuredAt: Date?
    @Published var httpVariation = "—"
    @Published var httpSuccess = "—"
    func measure(whileConnected: @escaping () -> Bool) async {
        guard !busy, whileConnected() else { return }; busy = true; defer { busy = false }
        measuredAt = nil; httpVariation = "—"; httpSuccess = "—"
        ip = "—"; latency = "—"; speed = "—"; message = ""
        let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForResource = 20; config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config); defer { session.finishTasksAndInvalidate() }
        do {
            let start = Date(); let (data, response) = try await session.data(from: URL(string: "https://api64.ipify.org?format=json")!)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, let obj = try JSONSerialization.jsonObject(with: data) as? [String: String], let address = obj["ip"] else { throw URLError(.badServerResponse) }
            guard whileConnected(), !Task.isCancelled else { message = "Соединение изменилось"; return }
            ip = address; latency = "\(Int(Date().timeIntervalSince(start) * 1000)) ms"
        } catch { message = "IP / HTTP latency unavailable" }
        var samples: [Double] = []
        for _ in 0..<3 {
            guard whileConnected(), !Task.isCancelled else { message = "Соединение изменилось"; return }
            let start = Date()
            do {
                var request = URLRequest(url: URL(string: "https://www.cloudflare.com/cdn-cgi/trace")!)
                request.timeoutInterval = 5
                let (_, response) = try await session.data(for: request)
                guard whileConnected(), !Task.isCancelled else { message = "Соединение изменилось"; return }
                if let http = response as? HTTPURLResponse, http.statusCode == 200 { samples.append(Date().timeIntervalSince(start) * 1000) }
            } catch {}
        }
        guard whileConnected(), !Task.isCancelled else { message = "Соединение изменилось"; return }
        httpSuccess = "\(samples.count)/3"
        if samples.count > 1 { httpVariation = String(format: "%.0f ms", (samples.max() ?? 0) - (samples.min() ?? 0)) }
        do {
            let start = Date(); let (data, response) = try await session.data(from: URL(string: "https://speed.cloudflare.com/__down?bytes=5000000")!)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, !data.isEmpty else { throw URLError(.badServerResponse) }
            guard whileConnected(), !Task.isCancelled else { message = "Соединение изменилось"; return }
            speed = String(format: "%.1f Mbps", Double(data.count) * 8 / max(Date().timeIntervalSince(start), 0.001) / 1_000_000)
        } catch { message += " Download test unavailable" }
        guard whileConnected(), !Task.isCancelled else { message = "Соединение изменилось"; return }
        measuredAt = Date()
    }
}
