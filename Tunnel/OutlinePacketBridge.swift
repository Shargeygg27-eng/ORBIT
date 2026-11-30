import Foundation
import OrbitCore

/// Outline-specific implementation. No Network Extension types are exposed.
final class OutlinePacketBridge: PacketBridge {
    let name = "Outline"
    private var tunnel: Tun2socksTunnelProtocol?
    private var client: OutlineClient?
    private var writer: OutlinePacketWriter?
    var isConnected: Bool { tunnel?.isConnected() == true }

    func start(port: Int, mtu: Int, output: @escaping (Data) -> Bool) throws {
        guard tunnel == nil else { throw TunnelFailure.busy }
        guard let result = OutlineNewClient("endpoint: 127.0.0.1:\(port)"),
              result.error == nil, let client = result.client else {
            throw TunnelFailure.bridgeStart
        }
        let writer = OutlinePacketWriter(output: output)
        let result2 = Tun2socksConnectOutlineTunnel(writer, client, true)
        guard let result2, result2.error == nil, let tunnel = result2.tunnel else {
            writer.invalidate()
            result2?.tunnel?.disconnect()
            throw TunnelFailure.bridgeStart
        }
        self.client = client
        self.writer = writer
        self.tunnel = tunnel
        guard isConnected else { stop(); throw TunnelFailure.bridgeDisconnected }
    }

    func write(_ packet: Data) throws -> Bool {
        guard let tunnel, tunnel.isConnected() else { throw TunnelFailure.bridgeDisconnected }
        var written = 0
        try tunnel.write(packet, ret0_: &written)
        guard written == packet.count else { throw TunnelFailure.packetWrite }
        return true
    }

    func stop() {
        writer?.invalidate()
        tunnel?.disconnect()
        tunnel = nil
        client = nil
        writer = nil
    }
}

private final class OutlinePacketWriter: NSObject, Tun2socksTunWriterProtocol {
    private let lock = NSLock()
    private var output: ((Data) -> Bool)?
    init(output: @escaping (Data) -> Bool) { self.output = output }

    func invalidate() {
        lock.lock()
        output = nil
        lock.unlock()
    }

    func close() throws { invalidate() }

    func write(_ p0: Data?, n: UnsafeMutablePointer<Int>?) throws {
        n?.pointee = 0
        guard let packet = p0, !packet.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        guard let output, output(packet) else { throw TunnelFailure.packetWrite }
        n?.pointee = packet.count
    }
}
