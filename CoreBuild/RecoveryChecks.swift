import Foundation
@main struct RecoveryChecks {
    static func main() {
        var policy = OrbitRecoveryPolicy()
        precondition(policy.nextDelay() == 2)
        precondition(policy.nextDelay() == 5)
        precondition(policy.nextDelay() == 10)
        precondition(policy.nextDelay() == nil)
        policy.reset()
        precondition(policy.attempts == 0)
        precondition(policy.nextDelay() == 2)
        print("Orbit recovery policy checks passed")
    }
}
