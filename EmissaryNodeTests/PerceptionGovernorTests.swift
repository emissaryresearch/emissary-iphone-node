import XCTest

final class PerceptionGovernorTests: XCTestCase {
    func testNominalThermalWithHealthyBatteryStaysNominal() {
        let state = PerceptionGovernor.state(thermal: .nominal, batteryLevel: 0.8, isPluggedIn: false)
        XCTAssertEqual(state, .nominal)
    }

    func testFairThermalHalvesVisionRate() {
        XCTAssertEqual(PerceptionGovernor.visionRateMultiplier(for: .fair), 0.5)
    }

    func testSeriousThermalStopsVisionButNotTheSession() {
        XCTAssertEqual(PerceptionGovernor.visionRateMultiplier(for: .serious), 0.0)
        XCTAssertFalse(PerceptionGovernor.shouldStopSession(for: .serious))
        XCTAssertTrue(PerceptionGovernor.shouldPauseResearch(for: .serious))
    }

    func testCriticalThermalStopsTheSessionAndReportsWarning() {
        XCTAssertTrue(PerceptionGovernor.shouldStopSession(for: .critical))
        XCTAssertTrue(PerceptionGovernor.shouldReportThermalWarning(for: .critical))
    }

    func testLowBatteryUnpluggedForcesCriticalEvenIfThermalIsNominal() {
        let state = PerceptionGovernor.state(thermal: .nominal, batteryLevel: 0.10, isPluggedIn: false)
        XCTAssertEqual(state, .critical)
    }

    func testLowBatteryWhilePluggedInDoesNotForceCritical() {
        let state = PerceptionGovernor.state(thermal: .nominal, batteryLevel: 0.10, isPluggedIn: true)
        XCTAssertEqual(state, .nominal)
    }

    func testMissingBatteryLevelNeverForcesCritical() {
        let state = PerceptionGovernor.state(thermal: .fair, batteryLevel: nil, isPluggedIn: false)
        XCTAssertEqual(state, .fair)
    }
}
