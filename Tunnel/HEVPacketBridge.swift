import Foundation
import Darwin
import HevSocks5Tunnel

/// The descriptor belongs to this adapter, not Network Extension.
/// HEV has global process state: a timed-out stop permanently disables
/// HEV in this extension process to prevent overlapping native instances.
final class HEVPacketBridge: PacketBridge {
    let name = "HEV Socks5 Tunnel 2.20.0"
    private static let lifecycle = NSLock()
    private static var occupied = false
    private static var poisoned = false
    private let lock = NSLock()
    private let readerQueue = DispatchQueue(label: "orbit.hev.output")
    private let workerQueue = DispatchQueue(label: "orbit.hev.native")
    private var source: DispatchSourceRead?
    private var local: Int32 = -1
    private var native: Int32 = -1
    private var active = false
    private var exited = false
    private var nativeStopTimedOut = false
    var safeToReplace: Bool {
        lock.lock()
        let instanceSafe = !nativeStopTimedOut && (!active && (exited || completion == nil))
        lock.unlock()
        Self.lifecycle.lock(); defer { Self.lifecycle.unlock() }
        return instanceSafe && !Self.occupied && !Self.poisoned
    }
    private var output: ((Data) -> Bool)?
    private var completion: DispatchGroup?
    private var mtu = 1400

    var isConnected: Bool {
        lock.lock(); defer { lock.unlock() }
        return active && !exited
    }

    func start(port: Int, mtu: Int, output: @escaping (Data) -> Bool) throws {
        guard (1...65535).contains(port), (1280...1500).contains(mtu) else { throw TunnelFailure.invalidConfig }
        Self.lifecycle.lock()
        guard !Self.occupied, !Self.poisoned else { Self.lifecycle.unlock(); throw TunnelFailure.busy }
        Self.occupied = true
        Self.lifecycle.unlock()
        var pair: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, SOCK_DGRAM, 0, &pair) == 0 else {
            Self.lifecycle.lock(); Self.occupied = false; Self.lifecycle.unlock()
            throw TunnelFailure.bridgeStart
        }
        let fd = pair[0], peer = pair[1]
        let flags = fcntl(fd, F_GETFL)
        guard flags >= 0, fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0 else {
            Darwin.close(fd); Darwin.close(peer)
            Self.lifecycle.lock(); Self.occupied = false; Self.lifecycle.unlock()
            throw TunnelFailure.bridgeStart
        }
        var yes: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
        _ = setsockopt(peer, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
        let config = """
        tunnel:
          mtu: \(mtu)
          ipv4: 198.18.0.1
          ipv6: 'fd00::1'
          icmp: 'off'
        socks5:
          address: 127.0.0.1
          port: \(port)
          udp: 'udp'
        misc:
          log-file: '/dev/null'
          log-level: error
          task-stack-size: 24576
          tcp-buffer-size: 4096
          max-session-count: 64
        """
        let data = Data(config.utf8)
        let group = DispatchGroup()
        let read = DispatchSource.makeReadSource(fileDescriptor: fd, queue: readerQueue)
        lock.lock()
        local = fd; native = peer; self.mtu = mtu
        active = true; exited = false; nativeStopTimedOut = false; self.output = output; completion = group; source = read
        lock.unlock()
        read.setEventHandler { [weak self] in self?.drain() }
        read.setCancelHandler { Darwin.close(fd) }
        read.resume()
        group.enter()
        workerQueue.async { [self] in
            _ = data.withUnsafeBytes { bytes in
                hev_socks5_tunnel_main_from_str(bytes.bindMemory(to: UInt8.self).baseAddress, UInt32(data.count), peer)
            }
            lock.lock()
            exited = true
            active = false
            native = -1
            lock.unlock()
            Darwin.close(peer)
            Self.lifecycle.lock(); Self.occupied = false; Self.lifecycle.unlock()
            group.leave()
        }
        // Native API has no readiness callback. This is a bounded early-exit
        // check, not an assertion that the SOCKS server is reachable.
        if group.wait(timeout: .now() + .milliseconds(150)) == .success {
            stop()
            throw TunnelFailure.bridgeStart
        }
    }

    func write(_ packet: Data) throws -> Bool {
        guard let first = packet.first, packet.count <= mtu else { throw TunnelFailure.packetWrite }
        let family: UInt32
        switch first >> 4 {
        case 4: family = UInt32(AF_INET)
        case 6: family = UInt32(AF_INET6)
        default: throw TunnelFailure.packetWrite
        }
        var header = family.bigEndian
        var framed = withUnsafeBytes(of: &header) { Data($0) }
        framed.append(packet)
        lock.lock(); defer { lock.unlock() }
        guard active, !exited, local >= 0 else { throw TunnelFailure.bridgeDisconnected }
        let count = framed.withUnsafeBytes { Darwin.send(local, $0.baseAddress, $0.count, 0) }
        // Drop datagrams on bounded queue pressure rather than blocking the VPN
        // lifecycle queue. TCP retransmission handles loss.
        if count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == ENOBUFS) { return false }
        guard count == framed.count else { throw TunnelFailure.packetWrite }
        return true
    }

    private func drain() {
        lock.lock(); let capacity = mtu + 4; lock.unlock()
        var buffer = [UInt8](repeating: 0, count: capacity)
        for _ in 0..<64 {
            lock.lock()
            guard active, local >= 0, let output else { lock.unlock(); return }
            let n = buffer.withUnsafeMutableBytes { Darwin.recv(local, $0.baseAddress, $0.count, 0) }
            if n <= 0 { lock.unlock(); return }
            if n >= 5 {
                let family = buffer.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
                let version = buffer[4] >> 4
                if (family == UInt32(AF_INET) && version == 4) || (family == UInt32(AF_INET6) && version == 6) {
                    _ = output(Data(buffer[4..<n]))
                }
            }
            lock.unlock()
        }
    }

    func stop() {
        lock.lock()
        let group = completion
        let mustQuit = !exited && group != nil
        active = false
        output = nil
        local = -1
        let read = source
        source = nil
        completion = nil
        lock.unlock()
        read?.cancel()
        if mustQuit { hev_socks5_tunnel_quit() }
        if let group, group.wait(timeout: .now() + .seconds(3)) == .timedOut {
            lock.lock(); nativeStopTimedOut = true; lock.unlock()
            Self.lifecycle.lock(); Self.poisoned = true; Self.lifecycle.unlock()
        }
    }
}
