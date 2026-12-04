import Foundation

/// D4's thermal/battery governor:
///   nominal: full rates.
///   fair: halve vision and pose rates.
///   serious: stop vision, keep location/heartbeat, pause research jobs.
///   critical, or battery < 15% unplugged: stop the perception session and report
///   device.thermal_warning.
enum GovernorState: String, Codable, Equatable {
    case nominal, fair, serious, critical
}

/// Pure decision logic - no UIKit/ProcessInfo dependency, so this is directly unit-testable
/// (see Tests/PerceptionGovernorTests.swift) without a simulator.
struct PerceptionGovernor {
    /// Apple's own ProcessInfo.ThermalState has 4 levels (nominal/fair/serious/critical) -
    /// mapped 1:1 onto GovernorState, which is also D4's own vocabulary.
    static func state(thermal: GovernorState, batteryLevel: Double?, isPluggedIn: Bool) -> GovernorState {
        if thermal == .critical { return .critical }
        if let level = batteryLevel, level < 0.15, !isPluggedIn { return .critical }
        return thermal
    }

    static func visionRateMultiplier(for state: GovernorState) -> Double {
        switch state {
        case .nominal: return 1.0
        case .fair: return 0.5       // D4: "halve vision and pose rates"
        case .serious, .critical: return 0.0   // D4: "stop vision"
        }
    }

    static func shouldPauseResearch(for state: GovernorState) -> Bool {
        state == .serious || state == .critical   // D4: "pause research jobs"
    }

    static func shouldStopSession(for state: GovernorState) -> Bool {
        state == .critical   // D4: "stop the perception session"
    }

    static func shouldReportThermalWarning(for state: GovernorState) -> Bool {
        state == .critical
    }
}
