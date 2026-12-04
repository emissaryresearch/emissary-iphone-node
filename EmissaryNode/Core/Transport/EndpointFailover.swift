import Foundation

/// D5: "Order: Tailscale host first -> MSI LAN IP (from the existing fallback config) -> queue."
/// Matches config/remote_access.json's own lan_fallback.order field on the Bridge side - keep
/// both in sync if the owner ever changes the order there.
enum TransportPath: String, Codable, Equatable {
    case tailscale, lan, queued
}

struct EndpointConfig: Equatable {
    var tailscaleHost: String       // e.g. "msi.tail21a0f7.ts.net"
    var lanHost: String?            // e.g. "192.168.1.81" - optional: unset until the owner confirms a stable LAN IP
    var lanPort: Int
    var tailscalePort: Int
}

/// Pure endpoint-selection logic - no actual networking here, so this is directly unit-testable
/// (Tests/EndpointFailoverTests.swift). `reachabilityCheck` is injected so a test can simulate
/// "Tailscale unreachable, LAN reachable" without a real network.
struct EndpointFailover {
    let config: EndpointConfig

    /// Returns the ordered list of candidate (path, host, port) to try, per D5. The actual
    /// Core/Transport client tries each in order, moving to the next only on a connection
    /// failure/timeout - never on an application-level error from a reachable endpoint (that's
    /// a real response, not a transport failure).
    func candidates() -> [(path: TransportPath, host: String, port: Int)] {
        var out: [(TransportPath, String, Int)] = [(.tailscale, config.tailscaleHost, config.tailscalePort)]
        if let lan = config.lanHost {
            out.append((.lan, lan, config.lanPort))
        }
        return out
    }

    /// True once every reachable candidate has been exhausted - the caller should queue the
    /// event (D5's bounded offline queue) rather than keep retrying synchronously.
    func isExhausted(afterAttempting attempted: Set<TransportPath>) -> Bool {
        let available = Set(candidates().map { $0.path })
        return attempted.isSuperset(of: available)
    }
}
