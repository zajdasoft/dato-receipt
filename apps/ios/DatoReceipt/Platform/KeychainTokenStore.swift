import Foundation
import Security

/// Tokens in the keychain as one generic-password item, readable only by this
/// app on this phone after the first unlock (so uploads can retry in the
/// background later), never in a backup.
@MainActor
final class KeychainTokenStore: TokenStore {
  private let service: String
  private let itemAccount = "tokens"

  /// `service` names the item, e.g. `com.zajdasoft.dato.receipt.onedrive`.
  init(service: String) {
    self.service = service
  }

  func load() -> StoredTokens? {
    var query = baseQuery
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else {
      return nil
    }
    return try? JSONDecoder().decode(StoredTokens.self, from: data)
  }

  func save(_ tokens: StoredTokens) throws {
    let data = try JSONEncoder().encode(tokens)
    let update: [String: Any] = [kSecValueData as String: data]
    let updated = SecItemUpdate(baseQuery as CFDictionary, update as CFDictionary)
    if updated == errSecSuccess {
      return
    }
    guard updated == errSecItemNotFound else {
      throw KeychainError.status(updated)
    }
    var item = baseQuery
    item[kSecValueData as String] = data
    item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    let added = SecItemAdd(item as CFDictionary, nil)
    guard added == errSecSuccess else {
      throw KeychainError.status(added)
    }
  }

  func clear() {
    _ = SecItemDelete(baseQuery as CFDictionary)
  }

  private var baseQuery: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: itemAccount,
    ]
  }
}

enum KeychainError: Error, Equatable {
  case status(OSStatus)
}
