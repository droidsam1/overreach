import Domain
import Foundation
import Security

/// All server details remain device-local and outside the app's backup format.
struct ModelServerKeychain: ModelServerStore {
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "app.overreach.model-server",
         kSecAttrAccount as String: "configuration"]
    }

    private struct Failure: Error {}

    func load() async throws -> ModelServerConfiguration? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw Failure() }
        return try JSONDecoder().decode(ModelServerConfiguration.self, from: data)
    }

    func save(_ configuration: ModelServerConfiguration) async throws {
        let data = try JSONEncoder().encode(configuration)
        let update = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw Failure() }
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else { throw Failure() }
    }

    func remove() async throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure() }
    }
}
