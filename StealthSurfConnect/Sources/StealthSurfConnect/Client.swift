import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
public enum APIError: Error { case invalidKey, invalidResponse, rejected(Int, Int?), confirmationRequired, invalidSettings, invalidEndpoint }
public struct VPNConfig: Decodable, Sendable {
 public let id: Int
 public let title: String?
 public let protocolName: String
 public let location_id: Int
 public let server_id: Int?
 public let connection_url: String?
 public let xray_config: String?
 public let is_extended_settings_enabled: Bool?
 public let flags: [String]?
 enum CodingKeys: String, CodingKey { case id,title,location_id,server_id,connection_url,xray_config,is_extended_settings_enabled,flags; case protocolName = "protocol" }
}
private struct Envelope: Decodable { let status: Bool?; let errorCode: Int? }
struct ResultEnvelope<T: Decodable>: Decodable { let data: T }
public struct Client {
 private let key: String
 private let session: URLSession
 public init(key: String) throws {
 guard key.range(of: "^stlth_[a-f0-9]{8}_[a-f0-9]{24}$", options: .regularExpression) != nil else { throw APIError.invalidKey }
 self.key = key
 let configuration = URLSessionConfiguration.ephemeral
 configuration.urlCache = nil
 configuration.httpCookieStorage = nil
 configuration.httpShouldSetCookies = false
 configuration.urlCredentialStorage = nil
 configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
 self.session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
 }
 static func endpoint(_ path: String, query: [URLQueryItem] = []) throws -> URL {
 guard path.range(of: "^/[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*\\z", options: .regularExpression) != nil else { throw APIError.invalidEndpoint }
 var components = URLComponents()
 components.scheme = "https"; components.host = "api.stealthsurf.net"; components.path = path
 if !query.isEmpty { components.queryItems = query }
 guard let url = components.url else { throw APIError.invalidEndpoint }
 return url
 }
 func request(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
 let url = try Self.endpoint(path, query: query)
 var req = URLRequest(url: url); req.httpMethod = method; req.httpBody = body
 req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
 req.setValue("application/json", forHTTPHeaderField: "Content-Type")
 req.timeoutInterval = 30
 let (data,response) = try await session.data(for:req)
 guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
 let envelope = try? JSONDecoder().decode(Envelope.self,from:data)
 guard (200...299).contains(http.statusCode), envelope?.status == true else { throw APIError.rejected(http.statusCode,envelope?.errorCode) }
 return data
 }
 public func profile() async throws -> Data { try await request("/profile") }
 public func configs() async throws -> [VPNConfig] {
  var result: [VPNConfig] = []
  var seen = Set<Int>()
  let limit = 1000
  for page in 0..<20 {
   try Task.checkCancellation()
   let data = try await request("/configs", query: [.init(name:"limit",value:String(limit)),.init(name:"offset",value:String(page * limit))])
   let rows = try JSONDecoder().decode(ResultEnvelope<[VPNConfig?]>.self,from:data).data
   var inserted = 0
   for config in rows.compactMap({$0}) where seen.insert(config.id).inserted {
    result.append(config); inserted += 1
   }
   if rows.count < limit { return result }
   guard inserted > 0 else { throw APIError.invalidResponse }
  }
  throw APIError.invalidResponse
 }
 public func locations() async throws -> Data { try await request("/locations") }
 public func servers(location: Int, protocolName: String) async throws -> Data { try await request("/configs/available-servers",query:[.init(name:"location_id",value:String(location)),.init(name:"protocol",value:protocolName)]) }
 public func updateSettings(id: Int, reviewedJSON: Data, confirmed: Bool = false) async throws -> Data {
 guard confirmed else { throw APIError.confirmationRequired }
 guard id > 0, let obj = try JSONSerialization.jsonObject(with:reviewedJSON) as? [String:Any], obj["location_id"] is Int, obj["protocol"] is String else { throw APIError.invalidSettings }
 try ConfigurationEditor.validateSettings(reviewedJSON)
 return try await request("/configs/\(id)/settings",method:"PATCH",body:reviewedJSON)
 }
}
private final class NoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
 func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
