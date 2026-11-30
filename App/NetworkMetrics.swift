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
    private var measurementGeneration = UUID()
    private var measurementSession: URLSession?
    @Published var latency = "—"
    @Published var speed = "—"
    @Published var busy = false
    @Published var message = ""
    @Published var measuredAt: Date?
    @Published var httpVariation = "—"
    @Published var httpSuccess = "—"
    func invalidateMeasurements() {
        measurementGeneration = UUID()
        measurementSession?.invalidateAndCancel()
        measurementSession = nil
        busy = false; measuredAt = nil; latency = "—"; speed = "—"
        httpVariation = "—"; httpSuccess = "—"; message = ""
    }
    func clearExit() {
        exitGeneration = UUID()
        exitTask?.cancel(); exitTask = nil
        ip = "—"; ipVersion = "IP"; ipFlag = nil; ipChecking = false
        exitCheckedAt = nil; exitReachable = nil
    }
    func refreshExit(whileConnected: @escaping () -> Bool) {
        guard !ipChecking else { return }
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
            let session = URLSession(configuration: config, delegate: OrbitMetricsNoRedirect(), delegateQueue: nil)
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
        guard !busy, whileConnected() else { return }
        let token = UUID(); measurementGeneration = token; busy = true
        defer { if measurementGeneration == token { busy = false } }
        func valid() -> Bool { measurementGeneration == token && whileConnected() && !Task.isCancelled }
        measuredAt = nil; httpVariation = "—"; httpSuccess = "—"
        latency = "—"; speed = "—"; message = ""
        refreshExit(whileConnected: whileConnected)
        let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForResource = 20; config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config, delegate: OrbitMetricsNoRedirect(), delegateQueue: nil)
        measurementSession = session
        defer { session.invalidateAndCancel(); if measurementSession === session { measurementSession = nil } }
        do {
            let start = DispatchTime.now().uptimeNanoseconds; let (data, response) = try await session.data(from: URL(string: "https://api64.ipify.org?format=json")!)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, let obj = try JSONSerialization.jsonObject(with: data) as? [String: String], let address = obj["ip"] else { throw URLError(.badServerResponse) }
            guard valid() else { return }
            guard OrbitExitGeo.addressBytes(address) != nil else { throw URLError(.badServerResponse) }
            latency = "\(Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)) ms"
        } catch { guard valid() else { return }; message = "HTTP-задержка не подтверждена" }
        var samples: [Double] = []
        for _ in 0..<3 {
            guard valid() else { return }
            let start = DispatchTime.now().uptimeNanoseconds
            do {
                var request = URLRequest(url: URL(string: "https://www.cloudflare.com/cdn-cgi/trace")!)
                request.timeoutInterval = 5
                let (_, response) = try await session.data(for: request)
                guard valid() else { return }
                if let http = response as? HTTPURLResponse, http.statusCode == 200 { samples.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000) }
            } catch {}
        }
        guard valid() else { return }
        httpSuccess = "\(samples.count)/3"
        if samples.count > 1 { httpVariation = String(format: "%.0f ms", (samples.max() ?? 0) - (samples.min() ?? 0)) }
        do {
            let start = DispatchTime.now().uptimeNanoseconds; let (data, response) = try await session.data(from: URL(string: "https://speed.cloudflare.com/__down?bytes=5000000")!)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, !data.isEmpty else { throw URLError(.badServerResponse) }
            guard valid() else { return }
            speed = String(format: "%.1f Mbps", Double(data.count) * 8 / max(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000, 0.001) / 1_000_000)
        } catch { guard valid() else { return }; message += " Тест загрузки не подтверждён" }
        guard valid() else { return }
        measuredAt = Date()
    }
}

private final class OrbitMetricsNoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
