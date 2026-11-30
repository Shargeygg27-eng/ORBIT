import Foundation

/// Pure, deterministic scheduling rules. Memory thresholds are advisory growth
/// thresholds, not iOS jetsam limits. Never change routing or disconnect here.
enum OrbitPerformancePolicy {
    enum Memory: String, Codable { case unknown, normal, elevated, high }
    static func memory(current: UInt64?, baseline: UInt64?) -> Memory {
        guard let current, let baseline, baseline > 0 else { return .unknown }
        let growth = current > baseline ? current - baseline : 0
        if growth >= 32 * 1_048_576 { return .high }
        if growth >= 16 * 1_048_576 { return .elevated }
        return .normal
    }
    static func pollSeconds(constrained: Bool, laboratory: Bool) -> Int {
        laboratory ? 3 : constrained ? 9 : 3
    }
    static func probeSeconds(constrained: Bool, memory: Memory) -> Int {
        constrained || memory == .high ? 120 : memory == .elevated ? 90 : 45
    }
    static func probeAttempts(constrained: Bool, memory: Memory) -> Int {
        constrained || memory == .high ? 1 : memory == .elevated ? 2 : 3
    }
    static func rate(previous: UInt64, current: UInt64, seconds: TimeInterval) -> Double? {
        guard current >= previous, seconds.isFinite, seconds > 0 else { return nil }
        return Double(current - previous) / seconds
    }
}
