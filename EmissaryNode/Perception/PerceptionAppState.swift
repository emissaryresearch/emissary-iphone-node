import Foundation

/// Mobile V4's own state object (separate from WorkerService - "don't rewrite the research
/// node," D3). Owns pairing/session state, the Governor, and the sensor adapters for the
/// Perception/Talk/Status tabs added alongside the existing Research Node tab in ContentView.
final class PerceptionAppState: ObservableObject {
    @Published var pairingSession: PairingSession
    @Published var governorState: GovernorState = .nominal
    @Published var sensorStates: [SensorKind: SensorState] = Dictionary(
        uniqueKeysWithValues: SensorKind.allCases.map { ($0, SensorState.unavailable) })
    @Published var activeTransportPath: TransportPath = .tailscale
    @Published var lastHeartbeatAt: Date?

    private var sensors: [SensorKind: SensorAdapter] = [:]

    init(endpointConfig: EndpointConfig = PerceptionAppState.defaultEndpointConfig()) {
        let failover = EndpointFailover(config: endpointConfig)
        let client = BridgeClient(failover: failover)
        self.pairingSession = PairingSession(client: client)

        // File 10 section 4 step 5's own order (Location -> Motion -> Vision -> ARKit): only
        // Location is a real adapter in this build; the rest stay unimplemented until each
        // gets its own owner device check.
        sensors[.location] = LocationAdapter()
        for kind in SensorKind.allCases where sensors[kind] == nil {
            sensors[kind] = UnimplementedSensorAdapter(kind: kind)
        }
        refreshSensorStates()
    }

    /// config/remote_access.json's own lan_fallback block, as it stood at Phase 1 build time
    /// (2026-12-04) - keep these two in sync if the Tailscale host or LAN IP ever changes.
    static func defaultEndpointConfig() -> EndpointConfig {
        EndpointConfig(tailscaleHost: "msi.tail21a0f7.ts.net", lanHost: "192.168.1.81", lanPort: 8766, tailscalePort: 8765)
    }

    func refreshSensorStates() {
        for (kind, adapter) in sensors {
            sensorStates[kind] = adapter.state
        }
    }

    func setPerceptionSessionActive(_ active: Bool) {
        PerceptionCapacityBridge.isReduced = active   // D4: Worker.swift's heartbeat reads this
    }

    func applyGovernorState(_ state: GovernorState) {
        governorState = state
        for adapter in sensors.values {
            adapter.applyGovernorState(state)
        }
        if PerceptionGovernor.shouldStopSession(for: state) {
            pairingSession.stop()
            setPerceptionSessionActive(false)
        }
        refreshSensorStates()
    }
}
