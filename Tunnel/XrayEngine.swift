import Foundation

/// Owns the local Xray instance independently of the packet bridge.
protocol ProxyEngine: AnyObject {
    func start(profile: String) throws -> Int
    func stop() throws
}

final class XrayEngine: ProxyEngine {
    private let api: XrayV3API
    private var started = false
    init(api: XrayV3API = XrayV3API()) { self.api = api }

    func start(profile: String) throws -> Int {
        guard !started else { throw TunnelFailure.busy }
        let input = try OrbitProfile.coreInput(profile)
        let converted = input.hasPrefix("{") ? input : try api.convertShareLinks(input)
        guard var root = try JSONSerialization.jsonObject(with: Data(converted.utf8)) as? [String: Any],
              let outbounds = root["outbounds"] as? [[String: Any]], outbounds.count == 1,
              let proto = outbounds[0]["protocol"] as? String,
              OrbitProfile.jsonProtocols.contains(proto) else {
            throw TunnelFailure.invalidConfig
        }
        let port = try api.freePort()
        root["inbounds"] = [[
            "tag": "orbit-socks-in", "listen": "127.0.0.1", "port": port,
            "protocol": "socks", "settings": ["auth": "noauth", "udp": true, "userLevel": 0]
        ]]
        root["log"] = ["loglevel": "warning", "access": "none"]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: root), as: UTF8.self)
        try api.start(json: json)
        started = true
        do {
            guard try api.running() else { throw TunnelFailure.bridgeStart }
        } catch {
            try? stop()
            throw error
        }
        return port
    }

    func stop() throws {
        guard started else { return }
        try api.stop()
        started = false
    }
}
