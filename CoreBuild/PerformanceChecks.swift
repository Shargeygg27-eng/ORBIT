import Foundation

@main struct PerformanceChecks {
    static func main() {
        let mb: UInt64 = 1_048_576
        precondition(OrbitPerformancePolicy.memory(current: nil, baseline: 20 * mb) == .unknown)
        precondition(OrbitPerformancePolicy.memory(current: 20 * mb, baseline: 24 * mb) == .normal)
        precondition(OrbitPerformancePolicy.memory(current: 40 * mb, baseline: 24 * mb) == .elevated)
        precondition(OrbitPerformancePolicy.memory(current: 56 * mb, baseline: 24 * mb) == .high)
        precondition(OrbitPerformancePolicy.pollSeconds(constrained: true, laboratory: false) == 9)
        precondition(OrbitPerformancePolicy.pollSeconds(constrained: true, laboratory: true) == 3)
        precondition(OrbitPerformancePolicy.probeAttempts(constrained: true, memory: .normal) == 1)
        precondition(OrbitPerformancePolicy.probeSeconds(constrained: false, memory: .high) == 120)
        precondition(OrbitPerformancePolicy.rate(previous: 100, current: 200, seconds: 2) == 50)
        precondition(OrbitPerformancePolicy.rate(previous: 100, current: 99, seconds: 2) == nil)
        precondition(OrbitPerformancePolicy.rate(previous: 100, current: 200, seconds: 0) == nil)
        print("Performance policy checks passed")
    }
}
