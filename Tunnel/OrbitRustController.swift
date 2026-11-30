import Foundation

enum OrbitRustController {
    static func plan(profile: String, settings: OrbitNetworkSettings, avoiding: Set<OrbitNetworkSettings.Engine> = []) throws -> [OrbitNetworkSettings.Engine] {
        try OrbitConfigEngine.validateSelection(profile, settings: settings)
        let compatible = OrbitEngineCompatibility.mask(profile: profile, settings: settings)
        let choice = OrbitEngineCompatibility.id(settings.effectiveEngine)
        // Manual selection is strict. Automatic recovery prefers a different
        // compatible engine, but may retry the original if no alternative exists.
        let avoided = avoiding.reduce(UInt32(0)) { $0 | (1 << OrbitEngineCompatibility.id($1)) }
        let preferred = choice == 0 ? compatible & ~avoided : compatible
        let mask = preferred == 0 ? compatible : preferred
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
