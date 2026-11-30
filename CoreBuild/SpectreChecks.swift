import Foundation
@main struct SpectreChecks {
    static func main() {
        precondition(OrbitSpectrePolicy.compare([1,2,3,4], [1,2,3,4]) == .match)
        precondition(OrbitSpectrePolicy.compare([1,2,3,4], [1,2,3,5]) == .mismatch)
        precondition(OrbitSpectrePolicy.compare([1,2,3,4], Array(repeating: 0, count: 16)) == .differentFamilies)
        precondition(OrbitSpectrePolicy.compare(nil, [1,2,3,4]) == .unavailable)
        precondition(OrbitSpectrePolicy.spread([9, 21, 12]) == 12)
        precondition(OrbitSpectrePolicy.spread([9]) == nil)
        let now = Date()
        precondition(OrbitSpectrePolicy.fresh(now, now: now))
        precondition(!OrbitSpectrePolicy.fresh(now.addingTimeInterval(-21), now: now))
        precondition(!OrbitSpectrePolicy.fresh(now.addingTimeInterval(1), now: now))
        precondition(OrbitSpectrePolicy.verdict(successes: 0, total: 0, comparison: .unavailable) == "Не проверено")
        print("SPECTRE policy checks passed")
    }
}
