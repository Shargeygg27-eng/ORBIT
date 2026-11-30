import Foundation
@main struct IntelligenceChecks {
    static func main() {
        typealias P = OrbitIntelligencePolicy
        precondition(P.assess(phase: .offline, fresh: false, failClosed: nil, engine: nil, bridge: nil, path: nil, external: nil) == .offline)
        precondition(P.assess(phase: .connected, fresh: false, failClosed: false, engine: true, bridge: true, path: true, external: true) == .stale)
        precondition(P.assess(phase: .recovering, fresh: true, failClosed: true, engine: false, bridge: false, path: nil, external: nil) == .failClosed)
        precondition(P.assess(phase: .connected, fresh: true, failClosed: false, engine: false, bridge: true, path: true, external: true) == .engine)
        precondition(P.assess(phase: .connected, fresh: true, failClosed: false, engine: true, bridge: true, path: false, external: true) == .path)
        precondition(P.assess(phase: .connected, fresh: true, failClosed: false, engine: true, bridge: true, path: true, external: false) == .external)
        precondition(P.assess(phase: .connected, fresh: true, failClosed: false, engine: true, bridge: true, path: true, external: nil) == .unverified)
        let now = Date()
        func sample(_ delay: Int?, _ age: Double) -> OrbitProbeSample {
            .init(date: now.addingTimeInterval(-age), delay: delay, network: "wifi", method: "tcp")
        }
        let rising = [sample(30, 30), sample(40, 20), sample(90, 10)]
        precondition(P.trend(rising, network: "wifi", transportRevision: nil, now: now) == .rising)
        precondition(P.trend(rising, network: "cellular", transportRevision: nil, now: now) == .insufficient)
        precondition(P.trend([sample(30, 30), sample(nil, 20), sample(31, 10)], network: "wifi", transportRevision: nil, now: now) == .failures)
        precondition(P.trend([sample(30, 30), sample(32, 20), sample(31, 10)], network: "wifi", transportRevision: nil, now: now) == .stable)
        print("Intelligence policy checks passed")
    }
}
