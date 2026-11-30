import Foundation
@main struct FailoverChecks {
    static func main() throws {
        let primary = "vless://test@example.org:443"
        let second = "vless://test@example.net:443"
        let id = UUID()
        let plan = OrbitFailoverPlan(primaryID: id, alternatives: [.init(id: UUID(), link: second)])
        _ = try plan.validated(primary: primary)
        let bad = OrbitFailoverPlan(primaryID: id, alternatives: [.init(id: id, link: second)])
        precondition((try? bad.validated(primary: primary)) == nil)
        let now = Date()
        let samples = [OrbitProbeSample(date: now, delay: 50, network: "wifi"), OrbitProbeSample(date: now, delay: 200, network: "cellular")]
        precondition(OrbitAdaptiveRank.score(samples, mode: .speed, now: now, network: "wifi") == 50)
        precondition(OrbitAdaptiveRank.score(samples, mode: .speed, now: now, network: "cellular") == 200)
        precondition(OrbitAdaptiveRank.score(samples, mode: .speed, now: now, network: "wired") == nil)
        print("Failover and network ranking checks passed")
    }
}
