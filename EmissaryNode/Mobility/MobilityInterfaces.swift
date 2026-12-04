import Foundation

/// D12: "Keep a Mobility/ module folder with interfaces only (MotionCommand, BaseStatus,
/// SafetyState). No implementation in V4.0." Reserved for a separately-approved V5 that adds a
/// robot base - nothing in this file is called from anywhere else in V4.0's own code.

/// A navigation hint the phone could one day offer a robot base's own controller - the base
/// always has final say (file 05's safety rule: "the phone is never the only safety sensor").
struct MotionCommand {
    var headingDegrees: Double
    var speedMetersPerSecond: Double
}

/// Mirrors the reserved `mobility.base_status` event kind (unused in V4.0).
struct BaseStatus {
    var isMoving: Bool
    var batteryLevel: Double?
    var lastSafetyStop: Date?
}

/// Mirrors the reserved `mobility.safety_stop` event kind (unused in V4.0).
enum SafetyState: String {
    case nominal, obstacleDetected, eStopPressed, commandStale
}

/// No conforming type ships in V4.0 - this exists only so a future V5 has a documented,
/// stable interface to implement against without touching Sensors/ or Core/.
protocol MobilityController {
    func send(_ command: MotionCommand)
    func currentStatus() -> BaseStatus
}
