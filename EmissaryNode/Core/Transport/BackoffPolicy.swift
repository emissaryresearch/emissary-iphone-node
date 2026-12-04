import Foundation

/// D7: "bounded retry with exponential backoff and jitter." Pure math, no Timer/async here -
/// the caller (BridgeClient) schedules the actual delay; this just computes how long.
struct BackoffPolicy {
    var baseSeconds: Double = 1.0
    var maxSeconds: Double = 60.0
    var maxAttempts: Int = 6

    /// attempt is 1-based (the first retry is attempt 1). Jitter is +/- up to 25% of the
    /// unjittered delay, via the injected `randomFraction` (0...1) so this stays deterministic
    /// in tests.
    func delay(forAttempt attempt: Int, randomFraction: Double) -> TimeInterval {
        let exponential = baseSeconds * pow(2.0, Double(max(0, attempt - 1)))
        let capped = min(exponential, maxSeconds)
        let jitterRange = capped * 0.25
        let jitter = (randomFraction * 2 - 1) * jitterRange   // randomFraction in [0,1] -> jitter in [-range, +range]
        return max(0, capped + jitter)
    }

    func isExhausted(afterAttempt attempt: Int) -> Bool {
        attempt >= maxAttempts
    }
}
