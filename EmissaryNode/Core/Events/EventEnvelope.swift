import Foundation

/// The observation envelope - matches docs/mobile_v4/03_BRIDGE_API_CONTRACT.md's "Example
/// observation envelope" and bridge/mobile_v4_schemas/envelope.schema.json EXACTLY (field names,
/// required-ness). Keep these two in lockstep: a field added on one side without the other
/// breaks every envelope the Bridge gateway would otherwise accept.
struct EventEnvelope: Codable, Equatable {
    var schemaVersion: String
    var eventId: String
    var sessionId: String
    var deviceId: String
    var capturedAt: Date
    var receivedAt: Date?
    var sequence: Int
    var kind: EventKind
    var source: String?
    var coordinateFrame: String?
    var payload: EventPayload
    var quality: EventQuality?
    var privacy: EventPrivacy?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case eventId = "event_id"
        case sessionId = "session_id"
        case deviceId = "device_id"
        case capturedAt = "captured_at"
        case receivedAt = "received_at"
        case sequence, kind, source
        case coordinateFrame = "coordinate_frame"
        case payload, quality, privacy
    }
}

struct EventQuality: Codable, Equatable {
    var confidence: Double?
    var uncertainty: String?
}

struct EventPrivacy: Codable, Equatable {
    var rawMediaIncluded: Bool
    var userSessionEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case rawMediaIncluded = "raw_media_included"
        case userSessionEnabled = "user_session_enabled"
    }
}

/// Every kind the Bridge's envelope.schema.json enum recognizes (03_BRIDGE_API_CONTRACT.md +
/// D12's reserved-but-unused mobility kinds + D8's keyframe stream). A raw string, not a Swift
/// enum with a `default` case, so an unrecognized kind from a future Bridge version fails to
/// *encode* rather than silently being sent as something else - see EventKind.init(rawValue:).
struct EventKind: RawRepresentable, Codable, Equatable, Hashable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }

    static let visionFaceDetected = EventKind(rawValue: "vision.face_detected")
    static let visionPersonTrack = EventKind(rawValue: "vision.person_track")
    static let visionObjectTrack = EventKind(rawValue: "vision.object_track")
    static let visionSceneSummary = EventKind(rawValue: "vision.scene_summary")
    static let visionKeyframe = EventKind(rawValue: "vision.keyframe")
    static let spatialCameraPose = EventKind(rawValue: "spatial.camera_pose")
    static let spatialPlaneDetected = EventKind(rawValue: "spatial.plane_detected")
    static let spatialMeshUpdate = EventKind(rawValue: "spatial.mesh_update")
    static let locationPosition = EventKind(rawValue: "location.position")
    static let locationHeading = EventKind(rawValue: "location.heading")
    static let motionDeviceAttitude = EventKind(rawValue: "motion.device_attitude")
    static let audioTranscript = EventKind(rawValue: "audio.transcript")
    static let deviceCapabilityChanged = EventKind(rawValue: "device.capability_changed")
    static let deviceThermalWarning = EventKind(rawValue: "device.thermal_warning")
    static let deviceNetworkState = EventKind(rawValue: "device.network_state")
    static let sessionStarted = EventKind(rawValue: "session.started")
    static let sessionPaused = EventKind(rawValue: "session.paused")
    static let sessionStopped = EventKind(rawValue: "session.stopped")
    // D12: reserved, unused in V4.0 - never actually emitted by Sensors/ or Mobility/ in this build.
    static let mobilityBaseStatus = EventKind(rawValue: "mobility.base_status")
    static let mobilitySafetyStop = EventKind(rawValue: "mobility.safety_stop")
}

/// A JSON-compatible dynamic payload - each event kind's own shape (see
/// bridge/mobile_v4_schemas/<kind>.schema.json for the authoritative field list per kind).
/// Swift has no first-class "arbitrary JSON object" Codable type, so this wraps
/// [String: Any]-equivalent storage in an Encodable/Decodable-safe way.
struct EventPayload: Codable, Equatable {
    var fields: [String: JSONValue]

    init(_ fields: [String: JSONValue]) { self.fields = fields }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        fields = try container.decode([String: JSONValue].self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(fields)
    }

    subscript(key: String) -> JSONValue? {
        get { fields[key] }
        set { fields[key] = newValue }
    }
}

/// Minimal JSON value box - just enough to round-trip an event payload without pulling in a
/// third-party dependency (D1: keep the dependency surface small for a CI-only build pipeline).
indirect enum JSONValue: Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null; return }
        if let v = try? container.decode(Bool.self) { self = .bool(v); return }
        if let v = try? container.decode(Double.self) { self = .number(v); return }
        if let v = try? container.decode(String.self) { self = .string(v); return }
        if let v = try? container.decode([JSONValue].self) { self = .array(v); return }
        if let v = try? container.decode([String: JSONValue].self) { self = .object(v); return }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let v): try container.encode(v)
        case .number(let v): try container.encode(v)
        case .bool(let v): try container.encode(v)
        case .array(let v): try container.encode(v)
        case .object(let v): try container.encode(v)
        case .null: try container.encodeNil()
        }
    }
}

extension EventEnvelope {
    static func dateFormatterISO8601() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        let formatter = dateFormatterISO8601()
        encoder.dateEncodingStrategy = .custom { date, enc in
            var container = enc.singleValueContainer()
            try container.encode(formatter.string(from: date))
        }
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        let formatter = dateFormatterISO8601()
        let fallback = ISO8601DateFormatter()  // without fractional seconds, for a "Z"-only timestamp
        decoder.dateDecodingStrategy = .custom { dec in
            let container = try dec.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = formatter.date(from: text) ?? fallback.date(from: text) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO-8601 date: \(text)")
        }
        return decoder
    }
}
