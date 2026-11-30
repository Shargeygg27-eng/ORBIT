import Foundation

enum OrbitRustController {
    static func plan(profile: String, settings: OrbitNetworkSettings) throws -> [OrbitNetworkSettings.Engine] {
        try settings.validate()
        _ = try OrbitProfile.single(profile)
        let mask = OrbitEngineCompatibility.mask(profile: profile, settings: settings)
        let choice = OrbitEngineCompatibility.id(settings.effectiveEngine)
        var encoded = orbit_controller_plan_v1(choice, mask)
        var plan: [OrbitNetworkSettings.Engine] = []
        while encoded != 0 && plan.count < 4 {
            let id = encoded & 15
            guard let engine = OrbitEngineCompatibility.order.first(where: { OrbitEngineCompatibility.id($0) == id }),
                  mask & (1 << id) != 0, !plan.contains(engine),
                  choice == 0 || choice == id else { throw TunnelFailure.invalidConfig }
            plan.append(engine)
            encoded >>= 4
        }
        guard encoded == 0, !plan.isEmpty, choice == 0 || plan.count == 1 else { throw TunnelFailure.invalidConfig }
        return plan
    }
}
