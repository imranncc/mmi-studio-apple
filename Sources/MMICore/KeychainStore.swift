import Foundation
import Security
import LocalAuthentication

public enum KeychainStore {
    private static let service = "com.example.mmistudio.chatgpt"
    public static func read(_ name: String, interactive: Bool = false) throws -> Data? {
        let context = LAContext(); context.interactionNotAllowed = !interactive
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: name, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationContext as String: context]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw StudioError.message("Unlock your device to access the saved ChatGPT connection.") }
        return result as? Data
    }
    public static func write(_ data: Data, name: String) throws {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name]
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var insert = q; insert[kSecValueData as String] = data
            insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else { throw StudioError.message("The ChatGPT connection could not be saved to Keychain.") }
        } else if status != errSecSuccess { throw StudioError.message("The saved ChatGPT connection could not be updated.") }
    }
}
