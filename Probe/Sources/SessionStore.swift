import Foundation
import Security

struct Session: Codable, Equatable {
    let server: URL
    let token: String
}

/// Keeps the session in the Keychain, readable while the phone is locked.
struct SessionStore {
    var service = "dev.rizwanahsan99.soulbeet.probe"

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "session"]
    }

    func save(_ session: Session) throws {
        try clear()
        var item = query
        item[kSecValueData] = try JSONEncoder().encode(session)
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        try check(SecItemAdd(item as CFDictionary, nil))
    }

    func load() throws -> Session? {
        var request = query
        request[kSecReturnData] = true
        var found: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return try (found as? Data).map { try JSONDecoder().decode(Session.self, from: $0) }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw NSError(domain: "Keychain", code: Int(status)) }
    }
}
