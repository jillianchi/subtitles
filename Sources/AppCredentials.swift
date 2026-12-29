import Foundation
import Security

// Injectable storage keeps offline checks away from the real Keychain.
protocol CredentialStorage {
    func read() throws -> Data?
    func write(_ data: Data) throws
}

enum CredentialStorageError: LocalizedError {
    case unavailable
    var errorDescription: String? {
        "Cannot access the login Keychain. Unlock it and try saving the API key again."
    }
}

struct LoginKeychain: CredentialStorage {
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "local.learning.conversation-companion.openrouter",
         kSecAttrAccount as String: "openrouter-api-key"]
    }

    func read() throws -> Data? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw CredentialStorageError.unavailable
        }
        return data
    }

    func write(_ data: Data) throws {
        // Update in place so replacing a key preserves its existing access rules.
        let update = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw CredentialStorageError.unavailable }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrLabel as String] = "Subtitles · OpenRouter API key"
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
            throw CredentialStorageError.unavailable
        }
    }
}

enum AppCredentials {
    static func validated(_ value: String) throws -> String {
        guard !value.isEmpty, value.utf8.count <= 4096,
              value.utf8.allSatisfy({ $0 > 32 && $0 < 127 }) else {
            throw SpeechSetupError.invalidKey
        }
        return value
    }

    static func load(using storage: any CredentialStorage = LoginKeychain()) throws -> String {
        guard let data = try storage.read(), let value = String(data: data, encoding: .utf8) else {
            throw SpeechSetupError.configuration
        }
        return try validated(value)
    }

    static func save(_ value: String, using storage: any CredentialStorage = LoginKeychain()) throws {
        let key = try validated(value)
        try storage.write(Data(key.utf8))
    }
}
