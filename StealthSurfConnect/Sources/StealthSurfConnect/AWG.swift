import Foundation
public struct AWGGenerated: Codable {
 public let h1,h2,h3,h4: String
 public let s1,s2,s3,s4: Int
}
public enum AWGEditor {
 public static func body(version: String, parameters: Data) throws -> Data {
  guard ["2.0","3.1"].contains(version), let p = try JSONSerialization.jsonObject(with: parameters) as? [String:Any], !p.isEmpty else { throw APIError.invalidSettings }
  for (key,range) in [("mtu",1280...1420),("port",1024...65535),("client_listen_port",1024...65535)] {
   if let value = p[key] { guard let n = value as? Int, n == 0 || range.contains(n) else { throw APIError.invalidSettings } }
  }
  return try JSONSerialization.data(withJSONObject:["protocol_version":version,"awg_params":p],options:[.sortedKeys])
 }
}
extension Client {
 public func generateAWG(id:Int) async throws -> AWGGenerated {
  guard id > 0 else { throw APIError.invalidSettings }
  let data = try await request("/configs/\(id)/awgConfig/generate",method:"POST")
  return try JSONDecoder().decode(ResultEnvelope<AWGGenerated>.self,from:data).data
 }
 public func updateAWG(id:Int, version:String, parameters:Data, confirmed:Bool = false) async throws -> UpdatedConnection {
  guard confirmed else { throw APIError.confirmationRequired }; guard id > 0 else { throw APIError.invalidSettings }
  let data = try await request("/configs/\(id)/awgConfig",method:"PATCH",body:AWGEditor.body(version:version,parameters:parameters))
  return try JSONDecoder().decode(ResultEnvelope<UpdatedConnection>.self,from:data).data
 }
 public func regenerateAWG(id:Int, confirmed:Bool = false) async throws -> UpdatedConnection {
  guard confirmed else { throw APIError.confirmationRequired }; guard id > 0 else { throw APIError.invalidSettings }
  let data = try await request("/configs/\(id)/awgConfig/regenerate",method:"POST")
  return try JSONDecoder().decode(ResultEnvelope<UpdatedConnection>.self,from:data).data
 }
 public func devices(id:Int) async throws -> Data {
  guard id > 0 else { throw APIError.invalidSettings }
  return try await request("/configs/\(id)/devices")
 }
}
