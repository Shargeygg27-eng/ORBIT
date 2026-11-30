import Foundation
import OrbitCore

final class OrbitNativeEngine: ProxyEngine {
    let choice: OrbitNetworkSettings.Engine
    private var port: Int?
    init(_ choice: OrbitNetworkSettings.Engine) { self.choice = choice }
    func start(profile: String, settings: OrbitNetworkSettings) throws -> Int {
        guard port == nil, settings.nativeCompatible else { throw TunnelFailure.invalidConfig }
        let json = try OrbitNativeProfile.outbound(profile, engine: choice)
        let next = try XrayV3API().freePort()
        var error: NSError?
        let ok: Bool
        // Retain the attempted instance until the selector calls stop.
        port = next
        if choice == .singBox {
            ok = OrbitextraStartSingBox(next, json, &error)
        } else {
            let root = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Mihomo",isDirectory:true)
            ok = OrbitextraStartMihomo(next, root.path, json, &error)
        }
        guard ok else { throw TunnelFailure.bridgeStart }
        return next
    }
    func stop() throws {
        guard port != nil else { return }
        if choice == .singBox {
            var error: NSError?
            guard OrbitextraStopSingBox(&error) else { throw TunnelFailure.bridgeStart }
        } else { OrbitextraStopMihomo() }
        port = nil
    }
    func running() -> Bool { port.map { OrbitextraListenerRunning($0) } ?? false }
    func version() -> String? { choice == .singBox ? "sing-box 1.14.6" : "Mihomo 1.19.34" }
}
