import Foundation

/// Owns the local Xray instance independently of the packet bridge.
protocol ProxyEngine: AnyObject {
    func start(profile: String, settings: OrbitNetworkSettings) throws -> Int
    func stop() throws
    func running() -> Bool
    func version() -> String?
}

final class XrayEngine: ProxyEngine {
    private let api: XrayV3API
    private var started = false
    init(api: XrayV3API = XrayV3API()) { self.api = api }

    func start(profile: String, settings: OrbitNetworkSettings) throws -> Int {
        guard !started else { throw TunnelFailure.busy }
        guard XrayV3API.setAssetDirectory(OrbitGeoStore.shared.assetDirectory.path) else { throw TunnelFailure.invalidConfig }
        let input = try OrbitProfile.coreInput(profile)
        let converted = input.hasPrefix("{") ? input : try api.convertShareLinks(input)
        guard let original = try JSONSerialization.jsonObject(with: Data(converted.utf8)) as? [String: Any] else { throw TunnelFailure.invalidConfig }
        let port = try api.freePort()
        let root = try settings.config(original, port: port)
        let json = String(decoding: try JSONSerialization.data(withJSONObject: root), as: UTF8.self)
        do {
            try api.start(json: json)
            started = true
        } catch {
            if (try? api.running()) == true { try? api.stop() }
            throw error
        }
        do {
            guard try api.running() else { throw TunnelFailure.bridgeStart }
        } catch {
            try? stop()
            throw error
        }
        return port
    }

    func running() -> Bool { started && ((try? api.running()) == true) }
    func version() -> String? { try? api.version() }

    func stop() throws {
        guard started else { return }
        try api.stop()
        started = false
    }
}
