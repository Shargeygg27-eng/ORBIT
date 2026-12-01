import Foundation

/// Read-only inspection of the installed executable's embedded Mach-O signature.
/// The unsigned source entitlement file and provisioning profile are not evidence
/// of the final code signature. This parser does not perform trust validation.
enum OrbitSigningAudit {
    struct Result {
        let state: String
        let entitlements: [String: Any]?
        var hasDER = false
        var applicationID: String? { entitlements?["application-identifier"] as? String }
        var teamID: String? { entitlements?["com.apple.developer.team-identifier"] as? String }
        var packetTunnel: Bool? {
            guard let entitlements else { return nil }
            return (entitlements["com.apple.developer.networking.networkextension"] as? [String])?.contains("packet-tunnel-provider") ?? false
        }
        var groups: [String] { entitlements?["com.apple.security.application-groups"] as? [String] ?? [] }
        func matches(bundle: String) -> Bool? {
            guard let applicationID, let separator = applicationID.firstIndex(of: ".") else { return nil }
            return String(applicationID[applicationID.index(after: separator)...]) == bundle
        }
        func summary(bundle: String) -> String {
            func flag(_ value: Bool?) -> String { value.map { $0 ? "yes" : "no" } ?? "unknown" }
            return state + "; DER=" + (hasDER ? "yes" : "no") + "; packet-tunnel=" + flag(packetTunnel)
                + "; app-id matches=" + flag(matches(bundle: bundle)) + "; groups=" + String(groups.count)
        }
    }
    private static func u32(_ data: Data, _ i: Int, little: Bool = false) -> UInt32? {
        guard i >= 0, i <= data.count - 4 else { return nil }
        let bytes = data[i..<(i+4)]
        return (little ? Array(bytes.reversed()) : Array(bytes)).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }
    static func parseSignature(_ data: Data) -> Result {
        guard u32(data,0) == 0xfade0cc0, let length = u32(data,4).map(Int.init),
              let count = u32(data,8).map(Int.init), length <= data.count, length >= 12,
              count <= 128, count <= (length - 12) / 8 else { return .init(state:"invalid superblob", entitlements:nil) }
        var xml: [String:Any]?
        var der = false
        for index in 0..<count {
            let at = 12 + index * 8
            guard let type = u32(data,at), let offset = u32(data,at+4).map(Int.init),
                  offset >= 12 + count*8, offset <= length-8,
                  let magic = u32(data,offset), let size = u32(data,offset+4).map(Int.init),
                  size >= 8, size <= length-offset else { return .init(state:"invalid signature slot", entitlements:nil) }
            if type == 7 && magic == 0xfade7172 { der = true }
            if type == 5 && magic == 0xfade7171 && size <= 256 * 1024 {
                let payload = data.subdata(in: (offset+8)..<(offset+size))
                xml = (try? PropertyListSerialization.propertyList(from: payload, options: [], format: nil)) as? [String:Any]
            }
        }
        return .init(state:xml == nil ? (der ? "DER only / XML unavailable" : "XML unavailable") : "XML signature read", entitlements:xml, hasDER:der)
    }
    static func read(executable: URL?) -> Result {
        guard let executable, let file = try? FileHandle(forReadingFrom: executable) else { return .init(state:"executable unavailable", entitlements:nil) }
        defer { try? file.close() }
        do {
            // Release IPA verification requires a thin arm64 executable; report
            // unsupported formats rather than guessing offsets or permissions.
            guard let header = try file.read(upToCount: 32), header.count == 32,
                  u32(header,0,little:true) == 0xfeedfacf,
                  let commands = u32(header,16,little:true).map(Int.init), commands <= 4096,
                  let bytes = u32(header,20,little:true).map(Int.init), bytes <= 1024*1024,
                  let table = try file.read(upToCount: bytes), table.count == bytes else {
                return .init(state:"unsupported Mach-O", entitlements:nil)
            }
            var cursor = 0
            for _ in 0..<commands {
                guard let cmd = u32(table,cursor,little:true),
                      let size = u32(table,cursor+4,little:true).map(Int.init),
                      size >= 8, cursor <= table.count-size else { return .init(state:"invalid load command", entitlements:nil) }
                if cmd == 0x1d {
                    guard size >= 16, let off = u32(table,cursor+8,little:true),
                          let length = u32(table,cursor+12,little:true).map(Int.init),
                          length >= 12, length <= 16*1024*1024 else { return .init(state:"invalid signature bounds", entitlements:nil) }
                    try file.seek(toOffset:UInt64(off))
                    guard let blob = try file.read(upToCount:length), blob.count == length else { return .init(state:"signature truncated", entitlements:nil) }
                    return parseSignature(blob)
                }
                cursor += size
            }
            return .init(state:"LC_CODE_SIGNATURE missing", entitlements:nil)
        } catch { return .init(state:"signature read error", entitlements:nil) }
    }
}
