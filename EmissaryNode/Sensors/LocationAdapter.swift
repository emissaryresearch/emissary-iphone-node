import CoreLocation
import Foundation

/// D8: "Location: When In Use, on 5 m change, max 1/s." D5: location.position payload is
/// WGS84 lat/lon with explicit accuracy - never fabricated when CoreLocation doesn't report it.
/// First sensor built per file 10's own step-5 order (Location -> Motion -> Vision -> ARKit) -
/// Motion/Vision/ARKit stay as UnimplementedSensorAdapter until each gets its own owner device
/// check, per that same build order.
final class LocationAdapter: NSObject, SensorAdapter, CLLocationManagerDelegate {
    let kind: SensorKind = .location
    private(set) var state: SensorState = .unavailable

    private let manager: CLLocationManager
    private var governorState: GovernorState = .nominal
    private var lastEmittedAt: Date = .distantPast
    var onEvent: ((EventPayload) -> Void)?

    init(manager: CLLocationManager = CLLocationManager()) {
        self.manager = manager
        super.init()
        self.manager.delegate = self
        self.manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        self.manager.distanceFilter = 5.0   // D8: "on 5 m change"
        refreshAuthorizationState()
    }

    private func refreshAuthorizationState() {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            state = (state == .active || state == .paused) ? state : .available
        case .denied, .restricted:
            state = .denied
        case .notDetermined:
            state = .unavailable
        @unknown default:
            state = .unavailable
        }
    }

    func applyGovernorState(_ newState: GovernorState) {
        governorState = newState
        // D4: location keeps running even at "serious" (only vision stops there); "critical"
        // stops the whole session, handled one layer up by PairingSession/App, not here.
    }

    func start(completion: @escaping (Result<Void, Error>) -> Void) {
        guard manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways else {
            manager.requestWhenInUseAuthorization()
            completion(.failure(SensorAdapterError.permissionDenied(.location)))
            return
        }
        manager.startUpdatingLocation()
        state = .active
        completion(.success(()))
    }

    func pause() {
        manager.stopUpdatingLocation()
        if state == .active { state = .paused }
    }

    func stop() {
        manager.stopUpdatingLocation()
        refreshAuthorizationState()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refreshAuthorizationState()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, state == .active else { return }
        // D8's own "max 1/s" cap, enforced here regardless of how often CoreLocation calls back.
        guard Date().timeIntervalSince(lastEmittedAt) >= 1.0 else { return }
        lastEmittedAt = Date()

        var fields: [String: JSONValue] = [
            "latitude": .number(location.coordinate.latitude),
            "longitude": .number(location.coordinate.longitude),
        ]
        fields["horizontal_accuracy_m"] = location.horizontalAccuracy >= 0 ? .number(location.horizontalAccuracy) : .null
        if location.verticalAccuracy >= 0 {
            fields["altitude_m"] = .number(location.altitude)
            fields["vertical_accuracy_m"] = .number(location.verticalAccuracy)
        } else {
            fields["altitude_m"] = .null
            fields["vertical_accuracy_m"] = .null
        }
        onEvent?(EventPayload(fields))
    }
}
