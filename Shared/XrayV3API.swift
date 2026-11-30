import Foundation
import OrbitCore

/// Thin, typed wrapper around libXray's exported API v3.
struct XrayV3API {
    enum Failure: Error {
        case invalidResponse
        case rejected
    }

    private let invoke: (String) -> String

    init(invoke: @escaping (String) -> String) { self.invoke = invoke }

    /// Uses the gomobile-exported LibXrayInvoke entry point.
    init() {
        self.invoke = { request in
            LibXrayInvoke(request)
        }
    }

    private struct Request<P: Encodable>: Encodable {
        let apiVersion = 3
        let method: String
        let payload: P
    }
    private struct Response<T: Decodable>: Decodable {
        let success: Bool
        let data: T?
        let error: String?
    }
    private struct Empty: Codable {}
    private struct Config: Encodable { let xrayJson: String }
    private struct FreePortsRequest: Encodable { let count: Int; let excludePorts: [Int] = [] }
    private struct FreePorts: Decodable { let ports: [Int] }
    private struct Version: Decodable { let version: String }
    private struct State: Decodable { let running: Bool }
    private struct Subscription: Encodable { let text: String }
    private struct DecodedSubscription: Decodable { let text: String }
    private struct ConvertShareLinks: Encodable { let text: String }
    private struct XrayConfigResponse: Decodable { let outbounds: [JSONValue] }
    private enum JSONValue: Decodable { case object([String: JSONValue]), array([JSONValue]), string(String), number(Double), bool(Bool), null
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if c.decodeNil() { self = .null }
            else if let v = try? c.decode(Bool.self) { self = .bool(v) }
            else if let v = try? c.decode(Double.self) { self = .number(v) }
            else if let v = try? c.decode(String.self) { self = .string(v) }
            else if let v = try? c.decode([String: JSONValue].self) { self = .object(v) }
            else { self = .array(try c.decode([JSONValue].self)) }
        }
    }

    private func call<P: Encodable, T: Decodable>(_ method: String, _ payload: P, as: T.Type) throws -> T {
        let bytes = try JSONEncoder().encode(Request(method: method, payload: payload))
        let raw = invoke(String(decoding: bytes, as: UTF8.self))
        let response = try JSONDecoder().decode(Response<T>.self, from: Data(raw.utf8))
        guard response.success else { throw Failure.rejected }
        guard let value = response.data else { throw Failure.invalidResponse }
        return value
    }

    struct ProbeItem: Encodable { let xrayJson: String; let outboundTag: String }
    struct ProbeResult: Decodable { let success: Bool; let delay: Int }
    private struct ProbeRequest: Encodable { let configs: [ProbeItem]; let timeout: Int; let url: String }
    private struct ProbeResponse: Decodable { let results: [ProbeResult] }
    func probe(_ items: [ProbeItem]) throws -> [ProbeResult] {
        let response = try call("pingBatch", ProbeRequest(configs: items, timeout: 6, url: "https://www.gstatic.com/generate_204"), as: ProbeResponse.self)
        guard response.results.count == items.count else { throw Failure.invalidResponse }
        return response.results
    }

    static func setAssetDirectory(_ path: String) -> Bool { LibXrayOrbitSetAssetDirectory(path) }

    func version() throws -> String {
        try call("xrayVersion", Empty(), as: Version.self).version
    }
    func running() throws -> Bool {
        try call("getXrayState", Empty(), as: State.self).running
    }
    func validate(json: String) throws {
        _ = try call("testXray", Config(xrayJson: json), as: Empty.self)
    }
    func start(json: String) throws {
        try validate(json: json)
        _ = try call("runXray", Config(xrayJson: json), as: Empty.self)
    }
    func freePort() throws -> Int {
        let response: FreePorts = try call("getFreePorts", FreePortsRequest(count: 1), as: FreePorts.self)
        guard let port = response.ports.first, (1...65535).contains(port) else { throw Failure.invalidResponse }
        return port
    }
    func stop() throws {
        _ = try call("stopXray", Empty(), as: Empty.self)
    }
    func decodeSubscription(_ text: String) throws -> String {
        try call("decodeSubscriptionText", Subscription(text: text), as: DecodedSubscription.self).text
    }
    /// Converts Xray share links or a subscription into a buildable Xray JSON config.
    func convertShareLinks(_ text: String) throws -> String {
        let bytes = try JSONEncoder().encode(Request(method: "convertShareLinksToXrayJson", payload: ConvertShareLinks(text: text)))
        let raw = invoke(String(decoding: bytes, as: UTF8.self))
        guard let root = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
              root["success"] as? Bool == true,
              let config = root["data"],
              JSONSerialization.isValidJSONObject(config) else { throw Failure.rejected }
        let data = try JSONSerialization.data(withJSONObject: config, options: [.sortedKeys])
        guard let json = String(data: data, encoding: .utf8) else { throw Failure.invalidResponse }
        return json
    }
}
