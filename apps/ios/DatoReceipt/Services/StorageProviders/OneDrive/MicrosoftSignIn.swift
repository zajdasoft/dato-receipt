import CryptoKit
import Foundation

/// Signs in to a Microsoft account with the OAuth 2.0 authorization code flow
/// and PKCE (a public client, no secret), keeps the tokens in a `TokenStore`
/// (the keychain) and refreshes the access token when it runs out. Only
/// `OneDriveProvider` uses it.
@MainActor
final class MicrosoftSignIn {
  /// An access token this close to its end is refreshed before use.
  static let refreshMargin: TimeInterval = 120

  private let configuration: OneDriveConfiguration
  private let transport: any HTTPTransport
  private let tokenStore: any TokenStore
  private let webSignIn: any WebSignIn
  private let now: @MainActor () -> Date
  private var tokens: StoredTokens?
  private var refreshing: Task<StoredTokens, any Error>?
  /// Counts sign-outs; a refresh started before one keeps nothing it gets back.
  private var signOuts = 0

  init(
    configuration: OneDriveConfiguration,
    transport: any HTTPTransport,
    tokenStore: any TokenStore,
    webSignIn: any WebSignIn,
    now: @escaping @MainActor () -> Date = { Date() }
  ) {
    self.configuration = configuration
    self.transport = transport
    self.tokenStore = tokenStore
    self.webSignIn = webSignIn
    self.now = now
    tokens = tokenStore.load()
  }

  var isSignedIn: Bool {
    tokens != nil
  }

  var account: String? {
    tokens?.account
  }

  /// Opens the sign-in sheet, then redeems the code for tokens.
  func signIn() async throws {
    let verifier = Self.randomCode()
    let state = Self.randomCode()
    guard var components = URLComponents(string: configuration.authorizeEndpoint) else {
      throw MicrosoftSignInError.unexpectedAnswer
    }
    components.queryItems = [
      URLQueryItem(name: "client_id", value: configuration.clientId),
      URLQueryItem(name: "response_type", value: "code"),
      URLQueryItem(name: "redirect_uri", value: configuration.redirectURI),
      URLQueryItem(name: "response_mode", value: "query"),
      URLQueryItem(name: "scope", value: OneDriveConfiguration.scopes.joined(separator: " ")),
      URLQueryItem(name: "state", value: state),
      URLQueryItem(name: "code_challenge", value: Self.challenge(for: verifier)),
      URLQueryItem(name: "code_challenge_method", value: "S256"),
      URLQueryItem(name: "prompt", value: "select_account"),
    ]
    guard let url = components.url else {
      throw MicrosoftSignInError.unexpectedAnswer
    }
    let callback = try await webSignIn.authorize(at: url, callbackScheme: configuration.callbackScheme)
    let answer = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
    func value(_ name: String) -> String? {
      answer.first { $0.name == name }?.value
    }
    guard value("state") == state else {
      throw MicrosoftSignInError.unexpectedAnswer
    }
    guard let code = value("code") else {
      if value("error") == "access_denied" {
        throw StorageSignInError.cancelled
      }
      throw MicrosoftSignInError.refused
    }
    let fresh = try await redeem([
      ("grant_type", "authorization_code"),
      ("code", code),
      ("redirect_uri", configuration.redirectURI),
      ("code_verifier", verifier),
    ])
    try keep(fresh)
  }

  /// Remembers the account's name for Nastavení.
  func remember(account: String?) {
    guard var current = tokens else {
      return
    }
    current.account = account
    try? keep(current)
  }

  /// A valid access token, refreshed first when it ran out or `refresh` asks
  /// for it (after Graph answered 401). Throws `.notSignedIn` without a
  /// sign-in, and `.signInExpired` (after signing out) when Microsoft no
  /// longer accepts the refresh token.
  func accessToken(refresh: Bool = false) async throws -> String {
    guard let current = tokens else {
      throw MicrosoftSignInError.notSignedIn
    }
    if !refresh, current.expiresAt > now().addingTimeInterval(Self.refreshMargin) {
      return current.accessToken
    }
    if let refreshing {
      return try await refreshing.value.accessToken
    }
    let task = Task { try await self.refreshed(current) }
    refreshing = task
    defer {
      if refreshing == task {
        refreshing = nil
      }
    }
    return try await task.value.accessToken
  }

  /// Forgets the tokens, here and in the keychain. Final: a refresh still in
  /// flight does not bring them back.
  func signOut() {
    signOuts += 1
    tokens = nil
    refreshing?.cancel()
    refreshing = nil
    tokenStore.clear()
  }

  private func refreshed(_ current: StoredTokens) async throws -> StoredTokens {
    let signOutsBefore = signOuts
    do {
      var fresh = try await redeem([("grant_type", "refresh_token"), ("refresh_token", current.refreshToken)])
      guard signOuts == signOutsBefore else {
        throw MicrosoftSignInError.notSignedIn
      }
      fresh.account = current.account
      if fresh.refreshToken.isEmpty {
        fresh.refreshToken = current.refreshToken
      }
      try keep(fresh)
      return fresh
    } catch MicrosoftSignInError.refused {
      guard signOuts == signOutsBefore else {
        throw MicrosoftSignInError.notSignedIn
      }
      signOut()
      throw MicrosoftSignInError.signInExpired
    }
  }

  private func keep(_ fresh: StoredTokens) throws {
    try tokenStore.save(fresh)
    tokens = fresh
  }

  /// Posts to the token endpoint; 400 (`invalid_grant`, `interaction_required`) is `.refused`.
  private func redeem(_ parameters: [(String, String)]) async throws -> StoredTokens {
    guard let url = URL(string: configuration.tokenEndpoint) else {
      throw MicrosoftSignInError.unexpectedAnswer
    }
    let form = [("client_id", configuration.clientId), ("scope", OneDriveConfiguration.scopes.joined(separator: " "))] + parameters
    var request = URLRequest(url: url, timeoutInterval: 30)
    request.httpMethod = "POST"
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.httpBody = Data(form.map { "\(Self.formEncoded($0.0))=\(Self.formEncoded($0.1))" }.joined(separator: "&").utf8)
    let response = try await transport.send(request)
    switch response.status {
    case 200:
      let answer = try JSONDecoder().decode(TokenAnswer.self, from: response.body)
      return StoredTokens(
        accessToken: answer.accessToken,
        refreshToken: answer.refreshToken ?? "",
        expiresAt: now().addingTimeInterval(TimeInterval(answer.expiresIn)),
        account: nil
      )
    case 400, 401:
      throw MicrosoftSignInError.refused
    default:
      throw MicrosoftSignInError.unexpectedStatus(response.status)
    }
  }

  private struct TokenAnswer: Decodable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: Int

    enum CodingKeys: String, CodingKey {
      case accessToken = "access_token"
      case refreshToken = "refresh_token"
      case expiresIn = "expires_in"
    }
  }

  /// RFC 3986 unreserved characters only; everything else percent-encoded.
  static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

  private static func formEncoded(_ text: String) -> String {
    text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? text
  }

  /// 32 random bytes, base64url: a PKCE verifier or a state.
  private static func randomCode() -> String {
    var generator = SystemRandomNumberGenerator()
    let bytes = (0..<32).map { _ in UInt8.random(in: UInt8.min...UInt8.max, using: &generator) }
    return base64URL(Data(bytes))
  }

  private static func challenge(for verifier: String) -> String {
    base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
  }

  private static func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}

enum MicrosoftSignInError: Error, Equatable {
  case notSignedIn
  /// Microsoft no longer accepts the sign-in; the user signs in again.
  case signInExpired
  /// The sign-in or the token endpoint said no.
  case refused
  /// An answer the app cannot use (another sign-in's state, unreadable).
  case unexpectedAnswer
  case unexpectedStatus(Int)
}
