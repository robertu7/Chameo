import Foundation
import Security

struct WidgetStatus: Codable, Equatable {
    let day: Date
    let captured: Bool?

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "Chameo Daily Status",
         kSecAttrAccount as String: "today"]
    }

    static func read() -> WidgetStatus? {
        var query = query
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    @discardableResult
    func publish() -> Bool {
        guard Self.read() != self, let data = try? JSONEncoder().encode(self) else { return false }
        let attributes = [kSecValueData as String: data]
        let status = SecItemUpdate(Self.query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = Self.query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }
}
