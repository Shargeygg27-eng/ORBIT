import Foundation

/// A single selectable outbound. Importing a subscription never silently
/// combines its servers into a single connection.
enum OrbitProfile {
    static let schemes: Set<String> = ["vless", "vmess", "trojan", "ss", "socks", "hysteria2", "hy2"]
    static let jsonProtocols: Set<String> = ["vless", "vmess", "trojan", "shadowsocks", "socks", "http", "wireguard", "hysteria", "masque"]
    static let maxBytes = 2_000_000

    enum Failure: LocalizedError {
        case unsupported, invalid, tooLarge
        var errorDescription: String? {
            switch self {
            case .unsupported: return "Неподдерживаемый формат профиля"
            case .invalid: return "Некорректный профиль"
            case .tooLarge: return "Слишком большой профиль или подписка"
            }
        }
    }

    static func decode64(_ value: String) -> Data? {
        var s = value.components(separatedBy: .whitespacesAndNewlines).joined()
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        s += String(repeating: "=", count: (4 - s.count % 4) % 4)
        return Data(base64Encoded: s)
    }

    static func single(_ input: String) throws -> String {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.utf8.count <= maxBytes else { throw Failure.tooLarge }
        if value.hasPrefix("{") {
            let root = try JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any]
            // Only outbound-only JSON is accepted here. Full configurations require
            // a separate editor and explicit routing/inbound review.
            guard let root, Set(root.keys) == Set(["outbounds"]),
                  let outbounds = root["outbounds"] as? [[String: Any]], outbounds.count == 1,
                  let proto = outbounds[0]["protocol"] as? String, jsonProtocols.contains(proto) else {
                throw Failure.unsupported
            }
            return String(decoding: try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]), as: UTF8.self)
        }
        guard !value.unicodeScalars.contains(where: {
            CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0)
        }), let marker = value.range(of: "://") else { throw Failure.invalid }
        let scheme = value[..<marker.lowerBound].lowercased()
        guard schemes.contains(scheme) else { throw Failure.unsupported }
        let body = String(value[marker.upperBound...])
        guard !body.isEmpty else { throw Failure.invalid }
        // Keep legacy base64 VMess links supported for existing installations.
        if scheme == "vmess", let bytes = decode64(body),
           let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] {
            _ = try legacyVMess(object)
            return "vmess://" + body
        }
        guard let url = URLComponents(string: scheme + "://" + body),
              let host = url.host, !host.isEmpty, let port = url.port, (1...65535).contains(port) else {
            throw Failure.invalid
        }
        if scheme != "socks" {
            guard let user = url.user, !user.isEmpty else { throw Failure.invalid }
        }
        return scheme + "://" + body
    }

    static func entries(_ input: String) throws -> [String] {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= maxBytes else { throw Failure.tooLarge }
        if text.hasPrefix("{") { return [try single(text)] }
        var body = text
        if !body.contains("://"), let bytes = decode64(body), let decoded = String(data: bytes, encoding: .utf8) { body = decoded }
        var seen = Set<String>()
        let result = body.components(separatedBy: .newlines).compactMap { try? single($0) }.filter { seen.insert($0).inserted }
        guard !result.isEmpty else { throw Failure.unsupported }
        return result
    }

    /// Convert the old base64 JSON VMess format to an outbound without silently
    /// dropping unknown transports or enabling insecure TLS.
    static func coreInput(_ input: String) throws -> String {
        let value = try single(input)
        if value.hasPrefix("vmess://"), let bytes = decode64(String(value.dropFirst(8))),
           let obj = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] {
            let root = try legacyVMess(obj)
            return String(decoding: try JSONSerialization.data(withJSONObject: root), as: UTF8.self)
        }
        return value
    }

    private static func legacyVMess(_ obj: [String: Any]) throws -> [String: Any] {
        func str(_ key: String) -> String { obj[key] as? String ?? (obj[key] as? NSNumber)?.stringValue ?? "" }
        let host = str("add"), id = str("id")
        guard !host.isEmpty, !id.isEmpty, let port = Int(str("port")), (1...65535).contains(port),
              str("aid").isEmpty || str("aid") == "0" else { throw Failure.invalid }
        let net = str("net").isEmpty ? "tcp" : str("net")
        let tls = str("tls")
        guard tls.isEmpty || tls == "none" || tls == "tls" else { throw Failure.unsupported }
        var stream: [String: Any] = ["network": net, "security": tls == "tls" ? "tls" : "none"]
        switch net {
        case "tcp":
            guard str("type").isEmpty || str("type") == "none" else { throw Failure.unsupported }
        case "ws", "httpupgrade":
            stream[net == "ws" ? "wsSettings" : "httpupgradeSettings"] = ["path": str("path").isEmpty ? "/" : str("path"), "host": str("host")]
        case "grpc":
            stream["grpcSettings"] = ["serviceName": str("path"), "authority": str("host")]
        default: throw Failure.unsupported
        }
        if tls == "tls" {
            var settings: [String: Any] = ["serverName": str("sni").isEmpty ? host : str("sni")]
            if !str("fp").isEmpty { settings["fingerprint"] = str("fp") }
            if !str("alpn").isEmpty { settings["alpn"] = str("alpn").split(separator: ",").map(String.init) }
            stream["tlsSettings"] = settings
        }
        return ["outbounds": [[
            "protocol": "vmess", "tag": "proxy",
            "settings": ["address": host, "port": port, "id": id, "security": str("scy").isEmpty ? "auto" : str("scy")],
            "streamSettings": stream
        ]]]
    }
}
