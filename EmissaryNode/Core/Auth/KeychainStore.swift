import Foundation
import Security

/// D6: "The phone gets a device credential (Keychain) plus short-lived session tokens (15 min,
/// refreshed)." The device credential is stored here so it survives an app re-install/AltStore
/// refresh (D2: "must store pairing/session state in the Keychain so it survives a re-install
/// or refresh without re-pairing, when the bundle id is unchanged") - session tokens are kept
/// in memory only (BridgeClient.setSessionToken), never written here, since they are
/// deliberately short-lived and re-minted via refresh rather than persisted.
struct KeychainStore {
    private let service = "com.emissaryresearch.mobilev4.device-credential"

    func save(nodeId: String, deviceCredential: String) -> Bool {
        delete(nodeId: nodeId)
        let data = deviceCredential.data(using: .utf8)!
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: nodeId,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    func load(nodeId: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: nodeId,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func delete(nodeId: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: nodeId,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
