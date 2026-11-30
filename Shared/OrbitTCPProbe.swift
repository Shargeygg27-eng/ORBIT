import Foundation
import Network

// A TCP handshake measures the selected server endpoint, not proxy authentication or internet speed.
enum OrbitTCPProbe {
    struct Endpoint: Equatable, Sendable { let host: String; let port: UInt16 }
    static func endpoint(_ profile: String) -> Endpoint? {
        guard let input = try? OrbitProfile.coreInput(profile) else { return nil }
        func make(_ host: String?, _ port: Int?) -> Endpoint? {
            guard let host, !host.isEmpty, let port, (1...65535).contains(port) else { return nil }
            return Endpoint(host: host.hasPrefix("[") && host.hasSuffix("]") ? String(host.dropFirst().dropLast()) : host, port: UInt16(port))
        }
        let udpOnly = ["kcp", "mkcp", "quic", "hysteria", "hysteria2", "hy2", "wireguard", "wg", "awg", "amneziawg", "tuic", "masque"]
        if input.hasPrefix("{") {
            guard let data = input.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let outs = root["outbounds"] as? [[String: Any]], outs.count == 1,
                  let out = outs.first, let proto = out["protocol"] as? String,
                  !udpOnly.contains(proto.lowercased()), out["proxySettings"] == nil,
                  let settings = out["settings"] as? [String: Any] else { return nil }
            let stream = out["streamSettings"] as? [String: Any]
            let transport = (stream?["network"] as? String ?? "tcp").lowercased()
            guard !udpOnly.contains(transport), (stream?["sockopt"] as? [String: Any])?["dialerProxy"] == nil else { return nil }
            if let nodes = (settings["vnext"] as? [[String: Any]]) ?? (settings["servers"] as? [[String: Any]]) {
                guard nodes.count == 1, let node = nodes.first else { return nil }
                return make(node["address"] as? String, node["port"] as? Int)
            }
            return make(settings["address"] as? String, settings["port"] as? Int)
        }
        guard let url = URLComponents(string: input), let scheme = url.scheme?.lowercased(),
              !udpOnly.contains(scheme) else { return nil }
        let transport = url.queryItems?.first(where: { $0.name.lowercased() == "type" || $0.name.lowercased() == "network" })?.value?.lowercased() ?? "tcp"
        guard !udpOnly.contains(transport) else { return nil }
        return make(url.host, url.port)
    }

    static func measure(_ endpoint: Endpoint, timeout: TimeInterval = 4) async -> Int? {
        guard !Task.isCancelled, let port = NWEndpoint.Port(rawValue: endpoint.port) else { return nil }
        let attempt = Attempt(endpoint: endpoint, port: port)
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in attempt.start(continuation, timeout: timeout) }
        }, onCancel: { attempt.cancel() })
    }

    private final class Attempt: @unchecked Sendable {
        private let queue = DispatchQueue(label: "orbit.tcp.probe", qos: .utility)
        private let connection: NWConnection
        private var continuation: CheckedContinuation<Int?, Never>?
        private var done = false
        private var started: UInt64 = 0
        init(endpoint: Endpoint, port: NWEndpoint.Port) {
            connection = NWConnection(host: NWEndpoint.Host(endpoint.host), port: port, using: .tcp)
        }
        func start(_ continuation: CheckedContinuation<Int?, Never>, timeout: TimeInterval) {
            queue.async {
                guard !self.done else { continuation.resume(returning: nil); return }
                self.continuation = continuation
                self.connection.stateUpdateHandler = { [weak self] state in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        let ns = DispatchTime.now().uptimeNanoseconds - self.started
                        self.finish(max(1, Int(ns / 1_000_000)))
                    case .failed, .cancelled: self.finish(nil)
                    default: break
                    }
                }
                self.started = DispatchTime.now().uptimeNanoseconds
                self.connection.start(queue: self.queue)
                self.queue.asyncAfter(deadline: .now() + timeout) { [weak self] in self?.finish(nil) }
            }
        }
        func cancel() { queue.async { self.finish(nil) } }
        private func finish(_ value: Int?) {
            guard !done else { return }
            done = true
            connection.stateUpdateHandler = nil
            connection.cancel()
            let pending = continuation; continuation = nil; pending?.resume(returning: value)
        }
    }
}
