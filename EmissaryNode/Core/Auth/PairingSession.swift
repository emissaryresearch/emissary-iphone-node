import Foundation

/// D6: the device's own side of pairing - enter the 6-digit code the dashboard showed, get back
/// a node_id + device_credential + session_token (bridge/mobile_v4.py's PairedDeviceInfo, over
/// POST /api/mobile/v4/pairing/claim). Session-state machine per D3's App/ spec:
/// idle -> pairing -> paired -> active -> paused -> stopped.
enum SessionPhase: String, Codable, Equatable {
    case idle, pairing, paired, active, paused, stopped
}

final class PairingSession: ObservableObject {
    @Published private(set) var phase: SessionPhase = .idle
    @Published private(set) var nodeId: String?
    @Published private(set) var lastError: String?

    private let client: BridgeClient
    private let keychain: KeychainStore

    init(client: BridgeClient, keychain: KeychainStore = KeychainStore()) {
        self.client = client
        self.keychain = keychain
    }

    func claim(code: String, deviceName: String, platform: String = "iOS", completion: @escaping (Bool) -> Void) {
        phase = .pairing
        client.post(path: "/api/mobile/v4/pairing/claim",
                    body: ["code": code, "device_name": deviceName, "platform": platform]) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let json):
                guard let nodeId = json["node_id"] as? String,
                      let credential = json["device_credential"] as? String,
                      let sessionToken = json["session_token"] as? String else {
                    self.phase = .idle
                    self.lastError = "pairing response was missing a required field"
                    completion(false)
                    return
                }
                _ = self.keychain.save(nodeId: nodeId, deviceCredential: credential)
                self.client.setSessionToken(sessionToken)
                self.nodeId = nodeId
                self.phase = .paired
                completion(true)
            case .failure(let error):
                self.phase = .idle
                self.lastError = "\(error)"
                completion(false)
            }
        }
    }

    func refreshSession(completion: @escaping (Bool) -> Void) {
        guard let nodeId, let credential = keychain.load(nodeId: nodeId) else {
            completion(false)
            return
        }
        client.post(path: "/api/mobile/v4/session/refresh",
                    body: ["node_id": nodeId, "device_credential": credential]) { [weak self] result in
            guard let self else { return }
            if case .success(let json) = result, let token = json["session_token"] as? String {
                self.client.setSessionToken(token)
                completion(true)
            } else {
                completion(false)
            }
        }
    }

    func start() { if phase == .paired || phase == .paused { phase = .active } }
    func pause() { if phase == .active { phase = .paused } }
    func stop() { phase = .stopped }
}
