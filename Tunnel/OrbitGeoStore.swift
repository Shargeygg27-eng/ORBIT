import Foundation

/// All methods are called on the provider's serialized lifecycle queue.
final class OrbitGeoStore {
    static let shared = OrbitGeoStore()
    private struct Pointer: Codable { var current: UUID?; var previous: UUID? }
    private var transfer: OrbitGeoManifest?
    private var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OrbitGeodata", isDirectory: true)
    }
    private var pointerURL: URL { root.appendingPathComponent("active.json") }
    private func directory(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    private func pointer() -> Pointer { (try? JSONDecoder().decode(Pointer.self, from: Data(contentsOf: pointerURL))) ?? Pointer() }
    private func write(_ value: Pointer) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: pointerURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func manifest(_ id: UUID) throws -> OrbitGeoManifest {
        let m = try JSONDecoder().decode(OrbitGeoManifest.self, from: Data(contentsOf: directory(id).appendingPathComponent("manifest.json")))
        guard m.id == id else { throw OrbitGeoError.invalid }
        try m.verify(directory(id))
        return m
    }
    private(set) var selected: UUID?
    var assetDirectory: URL { selected.map(directory) ?? Bundle.main.resourceURL! }
    var activeLabel: String { selected == nil ? "Встроенные базы" : "Обновлённые базы" }
    var pending: Bool { pointer().current != selected }
    func activate() {
        let p = pointer()
        selected = [p.current, p.previous].compactMap { $0 }.first { (try? manifest($0)) != nil }
        // Never delete a selected generation while an engine is using it.
        cleanup()
    }
    @discardableResult func rollback() -> Bool {
        guard let bad = selected else { return false }
        let p = pointer()
        let previous = p.previous.flatMap { $0 != bad && (try? manifest($0)) != nil ? $0 : nil }
        selected = previous
        try? write(Pointer(current: previous, previous: nil))
        return true
    }
    private func cleanup() {
        let p = pointer()
        let keep = Set([p.current, p.previous, selected, transfer?.id].compactMap { $0 })
        for url in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            if let id = UUID(uuidString: url.lastPathComponent), !keep.contains(id) { try? FileManager.default.removeItem(at: url) }
        }
    }
    func receive(_ command: OrbitGeoCommand) throws {
        let fm = FileManager.default
        switch command.kind {
        case .begin:
            guard let m = command.manifest, m.id == command.id, m.valid(), selected != m.id,
                  pointer().current != m.id, pointer().previous != m.id else { throw OrbitGeoError.invalid }
            if let old = transfer { try? fm.removeItem(at: directory(old.id)) }
            transfer = nil
            try fm.createDirectory(at: directory(m.id), withIntermediateDirectories: true)
            for name in ["geoip.dat","geosite.dat"] {
                guard fm.createFile(atPath: directory(m.id).appendingPathComponent(name).path, contents: nil, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]) else { throw OrbitGeoError.invalid }
            }
            transfer = m
        case .chunk:
            guard let m = transfer, m.id == command.id, let name = command.name,
                  ["geoip.dat","geosite.dat"].contains(name), let bytes = command.bytes,
                  !bytes.isEmpty, bytes.count <= 24 * 1024, let offset = command.offset, offset >= 0 else { throw OrbitGeoError.invalid }
            let max = name == "geoip.dat" ? m.ipSize : m.siteSize
            guard offset <= max - bytes.count else { throw OrbitGeoError.invalid }
            let h = try FileHandle(forWritingTo: directory(m.id).appendingPathComponent(name))
            defer { try? h.close() }
            guard try h.seekToEnd() == UInt64(offset) else { throw OrbitGeoError.invalid }
            try h.write(contentsOf: bytes)
        case .finish:
            guard let m = transfer, m.id == command.id else { throw OrbitGeoError.invalid }
            try m.verify(directory(m.id))
            try JSONEncoder().encode(m).write(to: directory(m.id).appendingPathComponent("manifest.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            try write(Pointer(current: m.id, previous: selected))
            transfer = nil
            cleanup()
        case .abort:
            if transfer?.id == command.id { transfer = nil; try? fm.removeItem(at: directory(command.id)) }
        case .reset:
            try write(Pointer())
            if let old = transfer { transfer = nil; try? fm.removeItem(at: directory(old.id)) }
            cleanup()
        }
    }
}
