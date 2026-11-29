import Foundation
extension SettingsDraft {
 public static func automatic(_ config: VPNConfig) throws -> SettingsDraft {
  guard config.flags?.contains("cantChangeSettings") != true, let extended = config.is_extended_settings_enabled, extended, let raw = config.xray_config, let o = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String:Any], o["xray_config"] is [String:Any] else { throw APIError.invalidSettings }
  let mapping = ["is_warp_enabled":"use_warp","is_reality_disabled":"disable_reality","is_sni_changed":"change_sni","is_sni_disabled":"disable_sni","is_family_filter_enabled":"enable_family_filter","is_block_bittorrent":"block_bittorrent","is_pass_all_traffic_through_vpn":"pass_all_traffic_through_vpn","is_xhttp_enabled":"use_xhttp","is_grpc_enabled":"use_grpc","is_grpc_multi_enabled":"grpc_multi_mode","is_fingerprint_randomized":"randomize_fingerprint","is_loopbacks_enabled":"use_loopbacks"]
  guard ["vless","trojan","trojan-2901","vless-2410"].contains(config.protocolName) else { throw APIError.invalidSettings }
  var body: [String:Any] = ["location_id":config.location_id,"protocol":config.protocolName,"use_extended_settings":extended]
  if let id = config.server_id { body["server_id"] = id }
  for (source,target) in mapping { guard let value = o[source] as? Bool else { throw APIError.invalidSettings }; body[target] = value }
  guard let dns = o["dns_preset"] else { throw APIError.invalidSettings }
  if let preset = dns as? String { body["dns_preset"] = preset; if preset == "custom" { guard let url = o["custom_dns_url"] as? String else { throw APIError.invalidSettings }; body["custom_dns_url"] = url } } else if !(dns is NSNull) { throw APIError.invalidSettings }
  return try SettingsDraft(configID:config.id, completeJSON:JSONSerialization.data(withJSONObject:body))
 }
}
