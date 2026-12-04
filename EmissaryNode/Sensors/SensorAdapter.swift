import Foundation

/// D3: "Sensors/: one adapter per sensor (Camera, Vision, Location, Motion, ARKit, Speech,
/// TTS). Each adapter can be enabled on its own and reports available/denied/active/paused/
/// unavailable." Every concrete adapter conforms to this one protocol so the Status tab and
/// device.capability_changed events have one uniform shape, regardless of which underlying
/// framework (AVFoundation, CoreLocation, ARKit, Speech...) a given sensor actually uses.
enum SensorState: String, Codable, Equatable {
    case available, denied, active, paused, unavailable
}

enum SensorKind: String, Codable, Equatable, CaseIterable {
    case camera, vision, location, motion, arkit, speech, tts
}

protocol SensorAdapter: AnyObject {
    var kind: SensorKind { get }
    var state: SensorState { get }
    /// Called by the Governor (D4) - a "fair" thermal state should propagate here as a reduced
    /// capture rate, not a hard stop; only "serious"/"critical" actually pause/stop a sensor.
    func applyGovernorState(_ state: GovernorState)
    func start(completion: @escaping (Result<Void, Error>) -> Void)
    func pause()
    func stop()
}

/// A no-op adapter used for a sensor kind not yet implemented in this build (Sensors are added
/// "one at a time" per file 10's own step 5) - reports `unavailable` honestly rather than
/// crashing or silently pretending to work.
final class UnimplementedSensorAdapter: SensorAdapter {
    let kind: SensorKind
    private(set) var state: SensorState = .unavailable

    init(kind: SensorKind) { self.kind = kind }

    func applyGovernorState(_ state: GovernorState) {}
    func start(completion: @escaping (Result<Void, Error>) -> Void) {
        completion(.failure(SensorAdapterError.notImplemented(kind)))
    }
    func pause() {}
    func stop() {}
}

enum SensorAdapterError: Error {
    case notImplemented(SensorKind)
    case permissionDenied(SensorKind)
}
