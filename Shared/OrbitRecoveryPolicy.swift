import Foundation

/// Bounded recovery policy. All callers serialize mutations on the tunnel queue.
struct OrbitRecoveryPolicy {
    private(set) var attempts = 0
    static let delays: [Int] = [2, 5, 10]
    mutating func nextDelay() -> Int? {
        guard attempts < Self.delays.count else { return nil }
        defer { attempts += 1 }
        return Self.delays[attempts]
    }
    mutating func reset() { attempts = 0 }
}
