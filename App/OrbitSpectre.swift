import Foundation
import Combine

private struct SpectreTiming: Sendable {
    var dns: Int?
    var tcp: Int?
    var tls: Int?
}

// A separate ephemeral session per request; no redirects, persistent cookies or cache.
private final class SpectreMetricsDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var timing = SpectreTiming()
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let transaction = metrics.transactionMetrics.last else { return }
        func ms(_ start: Date?, _ end: Date?) -> Int? {
            guard let start, let end else { return nil }
            let value = end.timeIntervalSince(start) * 1000
            guard value.isFinite, value >= 0, value < 120_000 else { return nil }
            return Int(value.rounded())
        }
        let next = SpectreTiming(dns: ms(transaction.domainLookupStartDate, transaction.domainLookupEndDate),
                                 tcp: transaction.networkProtocolName == "h3" ? nil : ms(transaction.connectStartDate, transaction.connectEndDate),
                                 tls: ms(transaction.secureConnectionStartDate, transaction.secureConnectionEndDate))
        lock.lock(); timing = next; lock.unlock()
    }
    func snapshot() -> SpectreTiming { lock.lock(); defer { lock.unlock() }; return timing }
}

@MainActor final class OrbitSpectre: ObservableObject {
    struct Reading: Identifiable {
        let id = UUID()
        let service: String
        let address: String?
        let elapsed: Int?
        let dns: Int?
        let connection: Int?
        let tls: Int?
    }
    @Published private(set) var readings: [Reading] = []
    @Published private(set) var country: String?
    @Published private(set) var running = false
    @Published private(set) var completed = false
    private var generation = UUID()
    private var activeSession: URLSession?

    var comparison: OrbitSpectrePolicy.Comparison {
        guard let cf = readings.first(where: { $0.service == "Cloudflare" && $0.address != nil }),
              let address = cf.address, let bytes = OrbitExitGeo.addressBytes(address) else { return .unavailable }
        let other = readings.first { row in
            row.service != "Cloudflare" && row.address.flatMap(OrbitExitGeo.addressBytes)?.count == bytes.count
        }
        if let other { return OrbitSpectrePolicy.compare(other.address.flatMap(OrbitExitGeo.addressBytes), bytes) }
        return readings.contains(where: { $0.service != "Cloudflare" && $0.address != nil }) ? .differentFamilies : .unavailable
    }
    var variation: Int? {
        OrbitSpectrePolicy.spread(readings.filter { $0.service == "Cloudflare" && $0.address != nil }.compactMap(\.elapsed))
    }
    var verdict: String {
        completed ? OrbitSpectrePolicy.verdict(successes: readings.filter { $0.address != nil }.count, total: readings.count, comparison: comparison) : "Не проверено"
    }
    var report: String {
        var lines = ["ORBIT SPECTRE", "Результат: " + verdict, "Сравнение: " + comparison.label]
        for row in readings {
            let state = row.address == nil ? "не подтверждено" : "ответ получен"
            let time = row.elapsed.map { String($0) + " мс" } ?? "—"
            lines.append(row.service + ": " + state + "; HTTPS " + time)
        }
        lines.append("Отчёт не содержит IP, геолокацию, профили или ключи. Отсутствие утечек не доказано.")
        return lines.joined(separator: "\n")
    }
    func invalidate() {
        generation = UUID()
        activeSession?.invalidateAndCancel()
        activeSession = nil
        running = false; completed = false; readings = []; country = nil
    }
    func run(allowed: @escaping () -> Bool) async {
        guard !running, allowed() else { return }
        invalidate()
        let token = generation
        running = true
        defer { if generation == token { running = false } }
        let endpoints = [("ipify IPv4", "https://api.ipify.org?format=json"),
                         ("ipify IPv6", "https://api6.ipify.org?format=json"),
                         ("Cloudflare", "https://www.cloudflare.com/cdn-cgi/trace"),
                         ("Cloudflare", "https://www.cloudflare.com/cdn-cgi/trace"),
                         ("Cloudflare", "https://www.cloudflare.com/cdn-cgi/trace")]
        for (service, endpoint) in endpoints {
            guard generation == token, allowed(), !Task.isCancelled else { if generation == token { invalidate() }; return }
            let reading = await measure(service: service, endpoint: endpoint)
            guard generation == token, allowed(), !Task.isCancelled else { if generation == token { invalidate() }; return }
            readings.append(reading)
        }
        if let address = readings.compactMap(\.address).first {
            let code = await Task.detached(priority: .utility) { OrbitExitGeo.country(address) }.value
            guard generation == token, allowed(), !Task.isCancelled else { if generation == token { invalidate() }; return }
            country = code
        }
        completed = true
    }
    private func measure(service: String, endpoint: String) async -> Reading {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 8
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.urlCredentialStorage = nil
        let delegate = SpectreMetricsDelegate()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        activeSession = session
        defer { session.invalidateAndCancel(); if activeSession === session { activeSession = nil } }
        var address: String?
        var elapsed: Int?
        let start = DispatchTime.now().uptimeNanoseconds
        do {
            let (data, response) = try await session.data(from: URL(string: endpoint)!)
            if let http = response as? HTTPURLResponse, http.statusCode == 200, data.count <= 16_384 {
                let candidate: String?
                if service == "Cloudflare" {
                    candidate = String(data: data, encoding: .utf8)?.split(separator: "\n").first(where: { $0.hasPrefix("ip=") }).map { String($0.dropFirst(3)) }
                } else {
                    candidate = (try? JSONSerialization.jsonObject(with: data) as? [String: String])?["ip"]
                }
                if let candidate, let bytes = OrbitExitGeo.addressBytes(candidate),
                   (service != "ipify IPv4" || bytes.count == 4), (service != "ipify IPv6" || bytes.count == 16) {
                    address = candidate
                    elapsed = Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
                }
            }
        } catch { }
        let timing = delegate.snapshot()
        return Reading(service: service, address: address, elapsed: elapsed, dns: timing.dns, connection: timing.tcp, tls: timing.tls)
    }
}
