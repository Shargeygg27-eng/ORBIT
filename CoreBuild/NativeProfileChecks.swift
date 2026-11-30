import Foundation
@main struct NativeProfileChecks {
    static func main() throws {
        let link = "vless://11111111-2222-4333-8444-555555555555@example.org:443?security=reality&type=tcp&flow=xtls-rprx-vision&sni=example.org&pbk=example&sid=abcd&fp=chrome"
        for e in [OrbitNetworkSettings.Engine.singBox,.mihomo] {
            let result = try OrbitNativeProfile.outbound(link,engine:e)
            let json = try JSONSerialization.jsonObject(with: Data(result.utf8)) as! [String:Any]
            precondition(json["type"] as? String == "vless")
            precondition(json["flow"] as? String == "xtls-rprx-vision")
            precondition(json["server"] as? String == "example.org")
            do { _ = try OrbitNativeProfile.outbound(link + "&unknown=true",engine:e); fatalError("unknown accepted") } catch {}
            do { _ = try OrbitNativeProfile.outbound(link.replacingOccurrences(of:"type=tcp",with:"type=xhttp"),engine:e); fatalError("unsupported transport accepted") } catch {}
            var s=OrbitNetworkSettings(); s.engineChoice=e
            do { try s.validate(); fatalError("smart routing ignored") } catch {}
            s.smartRouting=false; try s.validate()
            s.strictProtection=true
            do { try s.validate(); fatalError("strict ignored") } catch {}
        }
        print("Native engine conversion and compatibility checks passed")
    }
}
