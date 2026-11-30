import Foundation

/// Static compatibility only; no claim that the remote endpoint will connect.
enum OrbitEngineCompatibility {
    typealias Engine = OrbitNetworkSettings.Engine
    static let order: [Engine] = [.singBox, .mihomo, .ferrum, .xray]
    static func id(_ engine: Engine) -> UInt32 {
        switch engine { case .automatic: return 0; case .xray: return 1; case .ferrum: return 2; case .singBox: return 3; case .mihomo: return 4 }
    }
    static func reason(_ engine: Engine, profile: String?, settings: OrbitNetworkSettings) -> String? {
        switch engine {
        case .automatic, .xray: return nil
        case .ferrum:
            return settings.effectiveDNSMode == .plain ? nil : "Требуется обычный DNS"
        case .singBox, .mihomo:
            guard settings.nativeCompatible else { return "Требуется обычный DNS, глобальный режим и стандартный транспорт без пользовательских правил" }
            if let profile, (try? OrbitNativeProfile.outbound(profile, engine: engine)) == nil {
                return "Параметры профиля не поддерживаются адаптером"
            }
            return nil
        }
    }
    static func mask(profile: String, settings: OrbitNetworkSettings) -> UInt32 {
        order.reduce(0) { result, engine in
            reason(engine, profile: profile, settings: settings) == nil ? result | (1 << id(engine)) : result
        }
    }
}
