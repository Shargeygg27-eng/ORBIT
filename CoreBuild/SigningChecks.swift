import Foundation
@main struct SigningChecks {
    static func main() throws {
        func be(_ v: UInt32) -> Data { Data([UInt8(truncatingIfNeeded:v>>24),UInt8(truncatingIfNeeded:v>>16),UInt8(truncatingIfNeeded:v>>8),UInt8(truncatingIfNeeded:v)]) }
        let xml = try PropertyListSerialization.data(fromPropertyList:[
            "application-identifier":"TEAM.com.test",
            "com.apple.developer.team-identifier":"TEAM",
            "com.apple.developer.networking.networkextension":["packet-tunnel-provider"],
            "com.apple.security.application-groups":["group.com.test"]
        ],format:.xml,options:0)
        let slot = be(0xfade7171) + be(UInt32(8+xml.count)) + xml
        let blob = be(0xfade0cc0) + be(UInt32(20+slot.count)) + be(1) + be(5) + be(20) + slot
        let parsed = OrbitSigningAudit.parseSignature(blob)
        precondition(parsed.packetTunnel == true && parsed.matches(bundle:"com.test") == true)
        precondition(parsed.matches(bundle:"other") == false && parsed.groups == ["group.com.test"])
        precondition(parsed.teamID == "TEAM")
        precondition(OrbitSigningAudit.parseSignature(Data(blob.dropLast())).entitlements == nil)
        precondition(OrbitSigningAudit.parseSignature(Data()).entitlements == nil)
        print("Installed signature parser checks passed")
    }
}
