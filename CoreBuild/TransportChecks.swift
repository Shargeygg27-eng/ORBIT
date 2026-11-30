import Foundation
@main struct TransportChecks {
    static func main() throws {
        let source: [String: Any] = ["outbounds": [["protocol": "vless", "settings": ["address": "example.org", "port": 443, "id": "test"], "streamSettings": ["network": "tcp", "security": "tls", "tlsSettings": ["serverName": "example.org"]]]]]
        var options = OrbitTransportOptions()
        let base = try options.apply(source)
        precondition(base.count == 1)
        options.fragmentation = true
        options.fingerprint = .safari
        let changed = try options.apply(source)
        precondition(changed.count == 2)
        let stream = changed[0]["streamSettings"] as! [String: Any]
        precondition((stream["tlsSettings"] as? [String: Any])?["serverName"] as? String == "example.org")
        precondition((stream["tlsSettings"] as? [String: Any])?["fingerprint"] as? String == "safari")
        precondition((stream["sockopt"] as? [String: Any])?["dialerProxy"] as? String == "orbit-fragment-dialer")
        precondition(changed[1]["protocol"] as? String == "freedom")
        let root = ["outbounds": [["protocol": "vless", "streamSettings": ["network": "xhttp", "security": "tls", "xhttpSettings": ["extra": ["mode": "auto"]]]]]] as [String: Any]
        options.xhttpPadding = true
        let xhttp = try options.apply(root)
        precondition(xhttp.count == 1)
        let xstream = xhttp[0]["streamSettings"] as! [String: Any]
        precondition((xstream["xhttpSettings"] as? [String: Any])?["xPaddingBytes"] == nil)
        print("Transport override checks passed")
    }
}
