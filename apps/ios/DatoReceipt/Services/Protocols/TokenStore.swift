import Foundation

/// The tokens of a signed-in account; only the provider that owns them reads them.
struct StoredTokens: Codable, Equatable, Sendable {
  var accessToken: String
  var refreshToken: String
  var expiresAt: Date
  /// The account's name for Nastavení, e.g. "jana@firma.cz".
  var account: String?
}

/// Where a provider keeps its tokens between launches: the keychain on the phone.
@MainActor
protocol TokenStore: AnyObject {
  func load() -> StoredTokens?
  func save(_ tokens: StoredTokens) throws
  /// Removes the tokens.
  func clear()
}
