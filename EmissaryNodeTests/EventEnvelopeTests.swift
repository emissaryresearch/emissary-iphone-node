import Foundation
import XCTest

/// File 10 section 3's own test list: "Tests/: envelope encoding, frame labeling, governor
/// transitions, queue bounds, failover order." This file covers envelope encoding; the field
/// names/shape here must stay byte-for-byte compatible with bridge/mobile_v4_schemas/envelope.schema.json
/// and bridge/mobile_v4_schemas/vision.object_track.schema.json - a mismatch here would mean a
/// real device's upload gets rejected by the Bridge gateway's own schema validation.
final class EventEnvelopeTests: XCTestCase {
    func testEncodesSnakeCaseFieldNames() throws {
        let envelope = EventEnvelope(
            schemaVersion: "1.0", eventId: "evt-1", sessionId: "sess-1", deviceId: "dev-1",
            capturedAt: Date(timeIntervalSince1970: 1_780_000_000), receivedAt: nil, sequence: 42,
            kind: .visionObjectTrack, source: "ios.vision", coordinateFrame: "camera",
            payload: EventPayload(["track_id": .string("t1"), "label": .string("chair")]),
            quality: EventQuality(confidence: 0.91, uncertainty: nil), privacy: nil)

        let data = try EventEnvelope.makeEncoder().encode(envelope)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(json["event_id"] as? String, "evt-1")
        XCTAssertEqual(json["session_id"] as? String, "sess-1")
        XCTAssertEqual(json["device_id"] as? String, "dev-1")
        XCTAssertEqual(json["kind"] as? String, "vision.object_track")
        XCTAssertEqual(json["sequence"] as? Int, 42)
        XCTAssertNil(json["receivedAt"])  // must never leak a camelCase key
        XCTAssertNotNil(json["captured_at"])
    }

    func testRoundTripsThroughEncodeAndDecode() throws {
        let original = EventEnvelope(
            schemaVersion: "1.0", eventId: "evt-2", sessionId: "s", deviceId: "d",
            capturedAt: Date(timeIntervalSince1970: 1_780_000_000), receivedAt: nil, sequence: 1,
            kind: .locationPosition, source: nil, coordinateFrame: "wgs84",
            payload: EventPayload(["latitude": .number(37.0), "longitude": .number(-122.0)]),
            quality: nil, privacy: nil)

        let data = try EventEnvelope.makeEncoder().encode(original)
        let decoded = try EventEnvelope.makeDecoder().decode(EventEnvelope.self, from: data)
        XCTAssertEqual(decoded, original)
    }

    func testEveryDeclaredEventKindEncodesToItsDocumentedString() {
        let expectations: [(EventKind, String)] = [
            (.visionFaceDetected, "vision.face_detected"),
            (.visionPersonTrack, "vision.person_track"),
            (.visionObjectTrack, "vision.object_track"),
            (.visionSceneSummary, "vision.scene_summary"),
            (.visionKeyframe, "vision.keyframe"),
            (.spatialCameraPose, "spatial.camera_pose"),
            (.spatialPlaneDetected, "spatial.plane_detected"),
            (.spatialMeshUpdate, "spatial.mesh_update"),
            (.locationPosition, "location.position"),
            (.locationHeading, "location.heading"),
            (.motionDeviceAttitude, "motion.device_attitude"),
            (.audioTranscript, "audio.transcript"),
            (.deviceCapabilityChanged, "device.capability_changed"),
            (.deviceThermalWarning, "device.thermal_warning"),
            (.deviceNetworkState, "device.network_state"),
            (.sessionStarted, "session.started"),
            (.sessionPaused, "session.paused"),
            (.sessionStopped, "session.stopped"),
            (.mobilityBaseStatus, "mobility.base_status"),
            (.mobilitySafetyStop, "mobility.safety_stop"),
        ]
        for (kind, expected) in expectations {
            XCTAssertEqual(kind.rawValue, expected)
        }
    }
}

final class SequenceGeneratorTests: XCTestCase {
    func testSequenceIsMonotonicAndStartsAtOne() {
        let gen = SequenceGenerator()
        XCTAssertEqual(gen.next(), 1)
        XCTAssertEqual(gen.next(), 2)
        XCTAssertEqual(gen.next(), 3)
    }

    func testResetStartsOverAtOne() {
        let gen = SequenceGenerator()
        _ = gen.next(); _ = gen.next()
        gen.reset()
        XCTAssertEqual(gen.next(), 1)
    }
}
