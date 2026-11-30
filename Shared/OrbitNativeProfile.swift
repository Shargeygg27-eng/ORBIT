import Foundation

/// Deliberately narrow conversion. Reject any unknown behavior rather than
/// quietly dropping security, transport, routing or credential parameters.
enum OrbitNativeProfile {
    static func outbound(_ profile: String, engine: OrbitNetworkSettings.Engine) throws -> String {
        guard engine == .singBox || engine == .mihomo else { throw OrbitProfile.Failure.unsupported }
        let value = try OrbitProfile.single(profile)
        guard !value.hasPrefix("{"), let url = URLComponents(string: value),
              let host = url.host, let port = url.port, let scheme = url.scheme?.lowercased()
        else { throw OrbitProfile.Failure.unsupported }
        var q: [String: String] = [:]
        for item in url.queryItems ?? [] {
            guard q[item.name] == nil, let v = item.value else { throw OrbitProfile.Failure.unsupported }
            q[item.name] = v
        }
        let mihomo = engine == .mihomo
        var o: [String: Any] = ["server":host]
        o[mihomo ? "port" : "server_port"] = port
        func only(_ allowed: Set<String>) throws {
            guard Set(q.keys).isSubset(of: allowed) else { throw OrbitProfile.Failure.unsupported }
        }
        switch scheme {
        case "vless", "trojan":
            try only(["type","security","encryption","flow","sni","fp","pbk","sid","alpn","headerType"])
            guard q["type"] == nil || ["tcp","raw"].contains(q["type"]!),
                  q["headerType"] == nil || q["headerType"] == "none",
                  q["encryption"] == nil || q["encryption"] == "none",
                  let user = url.user, !user.isEmpty, url.password == nil
            else { throw OrbitProfile.Failure.unsupported }
            o["type"] = scheme
            if scheme == "vless" {
                guard UUID(uuidString: user) != nil else { throw OrbitProfile.Failure.invalid }
                o["uuid"] = user
                if let flow = q["flow"], !flow.isEmpty {
                    guard flow == "xtls-rprx-vision" else { throw OrbitProfile.Failure.unsupported }
                    o["flow"] = flow
                }
            } else {
                guard q["flow"] == nil else { throw OrbitProfile.Failure.unsupported }
                o["password"] = user
            }
            let security = q["security"] ?? (scheme == "trojan" ? "tls" : "none")
            guard ["tls","reality"].contains(security), security != "reality" || scheme == "vless" else { throw OrbitProfile.Failure.unsupported }
            if security != "reality" && (q["pbk"] != nil || q["sid"] != nil) { throw OrbitProfile.Failure.unsupported }
            let serverName = q["sni"] ?? host
            guard !serverName.isEmpty else { throw OrbitProfile.Failure.invalid }
            let fp = q["fp"] ?? "chrome"
            guard ["chrome","firefox","safari","edge","ios","android"].contains(fp) else { throw OrbitProfile.Failure.unsupported }
            if mihomo {
                o["tls"] = true
                o["network"] = "tcp"
                o[scheme == "trojan" ? "sni" : "servername"] = serverName
                o["client-fingerprint"] = fp
                o["udp"] = true
                o["skip-cert-verify"] = false
                if let a = q["alpn"] { o["alpn"] = a.split(separator:",").map(String.init) }
                if security == "reality" {
                    guard let key = q["pbk"], !key.isEmpty else { throw OrbitProfile.Failure.invalid }
                    o["reality-opts"] = ["public-key":key,"short-id":q["sid"] ?? ""]
                }
            } else {
                var tls: [String: Any] = ["enabled":true,"server_name":serverName,"insecure":false,"utls":["enabled":true,"fingerprint":fp]]
                if let a = q["alpn"] { tls["alpn"] = a.split(separator:",").map(String.init) }
                if security == "reality" {
                    guard let key = q["pbk"], !key.isEmpty else { throw OrbitProfile.Failure.invalid }
                    tls["reality"] = ["enabled":true,"public_key":key,"short_id":q["sid"] ?? ""]
                }
                o["tls"] = tls
            }
        case "socks":
            try only([])
            o["type"] = mihomo ? "socks5" : "socks"
            if mihomo { o["udp"] = true } else { o["version"] = "5" }
            if let user = url.user { o["username"] = user }
            if let password = url.password { o["password"] = password }
        case "ss":
            try only([])
            guard let raw = url.user else { throw OrbitProfile.Failure.invalid }
            let credential: String
            if let password = url.password { credential = raw + ":" + password }
            else if let bytes = OrbitProfile.decode64(raw), let decoded = String(data:bytes,encoding:.utf8) { credential = decoded }
            else { throw OrbitProfile.Failure.invalid }
            let parts = credential.split(separator:":",maxSplits:1,omittingEmptySubsequences:false)
            guard parts.count == 2, ["aes-128-gcm","aes-256-gcm","chacha20-ietf-poly1305","2022-blake3-aes-128-gcm","2022-blake3-aes-256-gcm","2022-blake3-chacha20-poly1305"].contains(String(parts[0])), !parts[1].isEmpty else { throw OrbitProfile.Failure.unsupported }
            o["type"] = mihomo ? "ss" : "shadowsocks"
            o[mihomo ? "cipher" : "method"] = String(parts[0])
            o["password"] = String(parts[1])
            if mihomo { o["udp"] = true }
        default: throw OrbitProfile.Failure.unsupported
        }
        return String(decoding:try JSONSerialization.data(withJSONObject:o,options:[.sortedKeys]),as:UTF8.self)
    }
}
