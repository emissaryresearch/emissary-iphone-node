import Foundation

/// A monotonic per-session sequence number (03_BRIDGE_API_CONTRACT.md: "UTC ISO-8601 timestamps
/// plus monotonic sequence numbers"). One instance per session - the Bridge gateway's own
/// ReplayGuard tracks "last sequence seen" per device, so this must never reset mid-session or
/// go backwards.
final class SequenceGenerator {
    private var current: Int = 0
    private let lock = NSLock()

    /// Starts at 1 for a brand-new session (0 is reserved as "never sent").
    func next() -> Int {
        lock.lock()
        defer { lock.unlock() }
        current += 1
        return current
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        current = 0
    }
}
