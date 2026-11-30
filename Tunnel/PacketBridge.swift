import Foundation

/// Packet-level boundary between Network Extension and a local SOCKS transport.
/// All lifecycle and input calls are serialized by the provider. Output may
/// arrive on a foreign thread. A stopped bridge must not emit further packets.
protocol PacketBridge: AnyObject {
    var name: String { get }
    var isConnected: Bool { get }
    func start(port: Int, mtu: Int, output: @escaping (Data) -> Bool) throws
    /// True only when the bridge accepted the packet; false means bounded pressure drop.
    func write(_ packet: Data) throws -> Bool
    func stop()
}

enum TunnelFailure: Int, LocalizedError {
    case missingProfile = 1, cancelled, busy, invalidConfig, bridgeStart, bridgeDisconnected, packetWrite
    var errorDescription: String? {
        switch self {
        case .missingProfile: return "Missing server configuration"
        case .cancelled: return "Tunnel start cancelled"
        case .busy: return "Tunnel already starting or running"
        case .invalidConfig: return "Invalid Xray configuration"
        case .bridgeStart: return "Could not start packet bridge"
        case .bridgeDisconnected: return "Packet bridge disconnected"
        case .packetWrite: return "Packet transfer failed"
        }
    }
}

enum PacketBridgeFactory {
    static func make(_ choice: OrbitNetworkSettings.Bridge) -> PacketBridge {
        switch choice {
        case .outline: return OutlinePacketBridge()
        case .hev: return HEVPacketBridge()
        }
    }
}
