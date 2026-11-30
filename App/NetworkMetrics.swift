import Foundation
import Combine

@MainActor final class NetworkMetrics: ObservableObject {
    @Published var ip = "—"
    @Published private(set) var ipVersion = "IP"
    @Published private(set) var ipFlag: String?
    @Published private(set) var ipChecking = false
    @Published private(set) var exitCheckedAt: Date?
    @Published private(set) var exitReachable: Bool?
    private var exitGeneration = UUID()
    private var exitTask: Task<Void, Never>?
    @Published var latency = "—"
    @Published var speed = "—"
    @Published var busy = false
    @Published var message = ""
    @Published var measuredAt: Date?
    @Published var httpVariation = "—"
    @Published var httpSuccess = "—"
    func clearExit() {
        exitGeneration = UUID()
        exitTask?.cancel(); exitTask = nil
        ip = "—"; ipVersion = "IP"; ipFlag = nil; ipChecking = false
        exitCheckedAt = nil; exitReachable = nil
    }
    func refreshExit(whileConnected: @escaping () -> Bool) {
        clearExit()
        guard whileConnected() else { return }
        let generation = exitGeneration
        ipChecking = true
        exitTask = Task { [weak self] in
            guard let self else { return }
            defer { if self.exitGeneration == generation { self.ipChecking = false; self.exitTask = nil } }
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 6; config.timeoutIntervalForResource = 10
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            let session = URLSession(configuration: config)
            defer { session.invalidateAndCancel() }
            for endpoint in ["https://api64.ipify.org?format=json", "https://api.ipify.org?format=json", "https://api6.ipify.org?format=json"] {
                guard self.exitGeneration == generation, whileConnected(), !Task.isCancelled else { return }
                do {
                    let (data, response) = try await session.data(from: URL(string: endpoint)!)
                    guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count < 4096,
                          let object = try JSONSerialization.jsonObject(with: data) as? [String: String],
                          let address = object["ip"], let bytes = OrbitExitGeo.addressBytes(address),
                          self.exitGeneration == generation, whileConnected(), !Task.isCancelled else { continue }
                    self.exitCheckedAt = Date(); self.exitReachable = true
                    self.ip = address; self.ipVersion = bytes.count == 4 ? "IPv4" : "IPv6"
                    let country = await Task.detached(priority: .utility) { OrbitExitGeo.country(address) }.value
                    guard self.exitGeneration == generation, whileConnected(), !Task.isCancelled else { return }
                    self.ipFlag = OrbitExitGeo.flag(country)
                    return
                } catch { continue }
            }
            guard self.exitGeneration == generation, whileConnected(), !Task.isCancelled else { return }
            self.exitCheckedAt = Date(); self.exitReachable = false
        }
    }
    func measure(whileConnected: @escaping () -> Bool) async {
        guard !busy, whileConnected() else { return }; busy = true; defer { busy = false }
        measuredAt = nil; httpVariation = "—"; httpSuccess = "—"
        latency = "—"; speed = "—"; message = ""
        refreshExit(whileConnected: whileConnected)
        let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForResource = 20; config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config); defer { session.finishTasksAndInvalidate() }
        do {
            let start = Date(); let (data, response) = try await session.data(from: URL(string: "https://api64.ipify.org?format=json")!)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, let obj = try JSONSerialization.jsonObject(with: data) as? [String: String], let address = obj["ip"] else { throw URLError(.badServerResponse) }
            guard whileConnected(), !Task.isCancelled else { message = "Соединение изменилось"; return }
            guard OrbitExitGeo.addressBytes(address) != nil else { throw URLError(.badServerResponse) }
            latency = "\(Int(Date().timeIntervalSince(start) * 1000)) ms"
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
