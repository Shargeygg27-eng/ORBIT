import Foundation

@main struct ProfileChecks {
    static func main() throws {
        for scheme in ["vless","vmess","trojan","ss","hysteria2","hy2"] {
            let link = "\(scheme)://example-user@example.org:443"
            precondition(try! OrbitProfile.single(link) == link)
        }
        precondition(try! OrbitProfile.single("socks://example.org:1080") == "socks://example.org:1080")
        for bad in ["https://example.org", "tuic://a@example.org:443", "vless://a@example.org:0", "vless://a@example.org:443\nss://b@example.org:443", "{\"outbounds\":[{\"protocol\":\"freedom\"}]}"] {
            do { _ = try OrbitProfile.single(bad); fatalError("accepted invalid profile") } catch {}
        }
        let text = "trojan://a@example.org:443\nss://b@example.org:443"
        let list = try OrbitProfile.entries(Data(text.utf8).base64EncodedString())
        precondition(list.count == 2)
        precondition(try! OrbitProfile.entries(text + "\n" + text).count == 2)
        let legacy = Data("{\"add\":\"example.org\",\"id\":\"00000000-0000-4000-8000-000000000001\",\"port\":\"443\",\"net\":\"ws\",\"tls\":\"tls\"}".utf8).base64EncodedString()
        let core = try OrbitProfile.coreInput("vmess://" + legacy)
        precondition(core.contains("wsSettings") && core.contains("vmess"))
        print("Orbit profile checks passed")
    }
}
