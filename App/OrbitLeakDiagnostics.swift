import Foundation
import Combine
import Darwin

/// Explicit external reachability tests; no offline baseline is collected.
@MainActor final class OrbitLeakDiagnostics: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var ipv4 = "Не проверено"
    @Published private(set) var ipv6 = "Не проверено"
    @Published private(set) var checkedAt: Date?
    @Published private(set) var note = ""
    private var generation = UUID()
    func invalidate() {
        generation = UUID(); running = false; checkedAt = nil
        ipv4 = "Не проверено"; ipv6 = "Не проверено"; note = ""
    }
    func run(connected: @escaping () -> Bool) async {
        guard !running, connected() else { return }
        let id = UUID(); generation = id
        running = true; defer { if generation == id { running = false } }
        checkedAt = nil; note = ""; ipv4 = "Проверка…"; ipv6 = "Проверка…"
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 10
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config, delegate: OrbitNoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        func test(_ url: String, family: Int32) async -> String {
            do {
                guard generation == id, connected(), !Task.isCancelled else { return "Отменено" }
                let (data, response) = try await session.data(from: URL(string: url)!)
                guard generation == id, connected(), !Task.isCancelled else { return "Соединение изменилось" }
                guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                      data.count < 4096,
                      let obj = try JSONSerialization.jsonObject(with: data) as? [String: String],
                      let ip = obj["ip"], OrbitNetworkSettings.ipFamily(ip) == family else { return "Ответ не подтверждён" }
                return ip
            } catch { return "Недоступен / не подтверждён" }
        }
        let v4 = await test("https://api.ipify.org?format=json", family: AF_INET)
        guard generation == id, connected(), !Task.isCancelled else { if generation == id { invalidate() }; return }
        let v6 = await test("https://api6.ipify.org?format=json", family: AF_INET6)
        guard generation == id else { return }
        guard connected(), !Task.isCancelled else {
            ipv4 = "Не подтверждено"; ipv6 = "Не подтверждено"; note = "Соединение изменилось"; return
        }
        ipv4 = v4; ipv6 = v6
        checkedAt = Date()
        note = "Это внешние адреса, наблюдаемые сервисом ipify. Без доверенного эталона и проверки DNS они не доказывают отсутствие утечек."
    }
}

// Fixed diagnostic endpoints must not redirect to unrelated destinations.
private final class OrbitNoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
