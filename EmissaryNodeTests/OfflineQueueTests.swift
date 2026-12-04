import Foundation
import XCTest

final class OfflineQueueTests: XCTestCase {
    private func makeEnvelope(id: String, sequence: Int, kind: EventKind = .locationPosition) -> EventEnvelope {
        EventEnvelope(schemaVersion: "1.0", eventId: id, sessionId: "s", deviceId: "d",
                     capturedAt: Date(), receivedAt: nil, sequence: sequence, kind: kind,
                     source: nil, coordinateFrame: nil, payload: EventPayload([:]), quality: nil, privacy: nil)
    }

    func testEnqueueAndDrain() {
        var queue = OfflineQueue(maxEvents: 500, maxBytes: 2_000_000)
        queue.enqueue(makeEnvelope(id: "e1", sequence: 1), byteSize: 100)
        XCTAssertEqual(queue.count, 1)
        let drained = queue.drain()
        XCTAssertEqual(drained.map { $0.eventId }, ["e1"])
        XCTAssertTrue(queue.isEmpty)
    }

    func testDropsOldestWhenEventCountCapExceeded() {
        var queue = OfflineQueue(maxEvents: 3, maxBytes: 2_000_000)
        for i in 1...4 {
            queue.enqueue(makeEnvelope(id: "e\(i)", sequence: i), byteSize: 10)
        }
        XCTAssertEqual(queue.count, 3)
        let ids = queue.drain().map { $0.eventId }
        XCTAssertEqual(ids, ["e2", "e3", "e4"])  // oldest (e1) dropped first
    }

    func testDropsOldestWhenByteCapExceeded() {
        var queue = OfflineQueue(maxEvents: 500, maxBytes: 250)
        queue.enqueue(makeEnvelope(id: "e1", sequence: 1), byteSize: 100)
        queue.enqueue(makeEnvelope(id: "e2", sequence: 2), byteSize: 100)
        queue.enqueue(makeEnvelope(id: "e3", sequence: 3), byteSize: 100)  // total 300 > 250 -> drop e1
        let ids = queue.drain().map { $0.eventId }
        XCTAssertEqual(ids, ["e2", "e3"])
    }

    func testNeverQueuesAKeyframe() {
        var queue = OfflineQueue()
        queue.enqueue(makeEnvelope(id: "kf1", sequence: 1, kind: .visionKeyframe), byteSize: 100)
        XCTAssertTrue(queue.isEmpty)
    }
}
