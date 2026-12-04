import Foundation

/// D5: "The offline queue only holds small, non-media events: max 500 events or 2 MB, oldest
/// dropped first. Never queue raw video, audio or a location trail [beyond bounded events]."
/// Matches config/mobile_v4.json's offline_queue_max_events/offline_queue_max_bytes on the
/// Bridge side (kept as the single source of truth for these two numbers; this struct takes
/// them as init parameters rather than hard-coding them again).
struct OfflineQueue {
    let maxEvents: Int
    let maxBytes: Int
    private(set) var events: [(envelope: EventEnvelope, byteSize: Int)] = []
    private(set) var totalBytes: Int = 0

    init(maxEvents: Int = 500, maxBytes: Int = 2 * 1024 * 1024) {
        self.maxEvents = maxEvents
        self.maxBytes = maxBytes
    }

    /// D8: keyframes/raw media are never queued - only small structured events. The caller
    /// (Core/Transport's uploader) is responsible for not calling enqueue() for a kind this
    /// queue shouldn't hold; this is enforced here too as the last line of defense.
    static let neverQueuedKinds: Set<EventKind> = [.visionKeyframe]

    mutating func enqueue(_ envelope: EventEnvelope, byteSize: Int) {
        guard !Self.neverQueuedKinds.contains(envelope.kind) else { return }
        events.append((envelope, byteSize))
        totalBytes += byteSize
        enforceBounds()
    }

    private mutating func enforceBounds() {
        while events.count > maxEvents || totalBytes > maxBytes {
            guard !events.isEmpty else { break }
            let dropped = events.removeFirst()   // oldest dropped first (D5)
            totalBytes -= dropped.byteSize
        }
    }

    mutating func drain() -> [EventEnvelope] {
        let out = events.map { $0.envelope }
        events.removeAll()
        totalBytes = 0
        return out
    }

    var isEmpty: Bool { events.isEmpty }
    var count: Int { events.count }
}
