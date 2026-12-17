import Foundation
import Security

/// One password in the user's login Keychain.
struct KeychainItem {
    let service: String
    let account: String

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    func read() throws -> String? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return (result as? Data).map { String(decoding: $0, as: UTF8.self) }
    }

    func write(_ value: String) throws {
        let data = [kSecValueData: Data(value.utf8)]
        let status = SecItemUpdate(query as CFDictionary, data as CFDictionary)
        try check(status == errSecItemNotFound ? SecItemAdd(query.merging(data) { $1 } as CFDictionary, nil) : status)
    }

    func delete() throws { try check(SecItemDelete(query as CFDictionary)) }

    private func check(_ status: OSStatus) throws {
        guard status != errSecSuccess else { return }
        throw CuvantError("Keychain: \(SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)")")
    }
}
