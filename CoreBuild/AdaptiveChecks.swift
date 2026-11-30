import Foundation
@main struct AdaptiveChecks {
    static func main() {
        let now = Date()
        let good = OrbitProbeSample(date: now, delay: 100)
        let failure = OrbitProbeSample(date: now, delay: nil)
        let stale = OrbitProbeSample(date: now.addingTimeInterval(-901), delay: 1)
        precondition(OrbitAdaptiveRank.score([good], mode: .speed, now: now) == 100)
        precondition(OrbitAdaptiveRank.score([stale], mode: .speed, now: now) == nil)
        precondition(OrbitAdaptiveRank.score([good, failure], mode: .stability, now: now) == nil)
        precondition(OrbitAdaptiveRank.score([failure, good], mode: .stability, now: now)! > OrbitAdaptiveRank.score([good, good], mode: .stability, now: now)!)
        print("Adaptive ranking checks passed")
    }
}
