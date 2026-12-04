import XCTest

/// D5: "Order: Tailscale host first -> MSI LAN IP -> queue."
final class EndpointFailoverTests: XCTestCase {
    func testOrderIsTailscaleThenLan() {
        let config = EndpointConfig(tailscaleHost: "msi.tail21a0f7.ts.net", lanHost: "192.168.1.81", lanPort: 8766, tailscalePort: 8765)
        let failover = EndpointFailover(config: config)
        let candidates = failover.candidates()
        XCTAssertEqual(candidates.map { $0.path }, [.tailscale, .lan])
        XCTAssertEqual(candidates[0].host, "msi.tail21a0f7.ts.net")
        XCTAssertEqual(candidates[0].port, 8765)
        XCTAssertEqual(candidates[1].host, "192.168.1.81")
        XCTAssertEqual(candidates[1].port, 8766)
    }

    func testNoLanHostConfiguredMeansOnlyTailscaleIsACandidate() {
        let config = EndpointConfig(tailscaleHost: "msi.tail21a0f7.ts.net", lanHost: nil, lanPort: 8766, tailscalePort: 8765)
        let failover = EndpointFailover(config: config)
        XCTAssertEqual(failover.candidates().map { $0.path }, [.tailscale])
    }

    func testIsExhaustedOnlyAfterEveryCandidateAttempted() {
        let config = EndpointConfig(tailscaleHost: "h", lanHost: "l", lanPort: 1, tailscalePort: 2)
        let failover = EndpointFailover(config: config)
        XCTAssertFalse(failover.isExhausted(afterAttempting: [.tailscale]))
        XCTAssertTrue(failover.isExhausted(afterAttempting: [.tailscale, .lan]))
    }
}

final class BackoffPolicyTests: XCTestCase {
    func testDelayGrowsExponentiallyUpToTheCap() {
        let policy = BackoffPolicy(baseSeconds: 1.0, maxSeconds: 10.0, maxAttempts: 10)
        XCTAssertEqual(policy.delay(forAttempt: 1, randomFraction: 0.5), 1.0, accuracy: 0.01)
        XCTAssertEqual(policy.delay(forAttempt: 2, randomFraction: 0.5), 2.0, accuracy: 0.01)
        XCTAssertEqual(policy.delay(forAttempt: 10, randomFraction: 0.5), 10.0, accuracy: 0.01)  // capped
    }

    func testJitterStaysWithinBounds() {
        let policy = BackoffPolicy(baseSeconds: 4.0, maxSeconds: 60.0, maxAttempts: 10)
        let low = policy.delay(forAttempt: 1, randomFraction: 0.0)
        let high = policy.delay(forAttempt: 1, randomFraction: 1.0)
        XCTAssertLessThan(low, 4.0)
        XCTAssertGreaterThan(high, 4.0)
    }

    func testExhaustionAfterMaxAttempts() {
        let policy = BackoffPolicy(maxAttempts: 3)
        XCTAssertFalse(policy.isExhausted(afterAttempt: 2))
        XCTAssertTrue(policy.isExhausted(afterAttempt: 3))
    }
}
