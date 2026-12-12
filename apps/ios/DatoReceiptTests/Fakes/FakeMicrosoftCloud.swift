import Foundation
@testable import DatoReceipt

/// The Microsoft identity platform's token endpoint and a OneDrive behind
/// Microsoft Graph, in memory, answering like the real services do for the
/// calls the app makes. Drive paths are kept decoded (`Účtenky/2026/12/a.pdf`).
@MainActor
final class FakeMicrosoftCloud: HTTPTransport {
  struct DriveFile: Equatable {
    let id: String
    let data: Data
  }

  static let authorizationCode = "code-1"
  static let refreshToken = "refresh-1"
  static let uploadHost = "upload.example"

  /// Without a connection every request throws like `URLSession` does offline.
  var online = true
  /// Access tokens Graph accepts; empty it to make every token expire.
  var acceptedAccessTokens: Set<String> = []
  var refreshTokenIsValid = true
  /// Answers the next content upload with this status instead of storing it (e.g. 409).
  var nextUploadStatus: Int?
  var accountName = "jana@firma.cz"
  /// Holds every refresh-token request until `releaseTokenRequests()` (or
  /// `releaseOldestTokenRequest()`), to act while a refresh is in flight; a
  /// sign-in's code redemption goes through.
  var holdsTokenRequests = false
  private(set) var heldTokenRequests: [CheckedContinuation<Void, Never>] = []
  private(set) var files: [String: DriveFile] = [:]
  private(set) var requests: [URLRequest] = []
  private(set) var tokenRequests: [[String: String]] = []
  private var issuedAccessTokens = 0
  private var issuedItems = 0
  private var uploadSessions: [String: (path: String, total: Int, received: Data)] = [:]

  /// Graph requests only, as `METHOD url`.
  var graphCalls: [String] {
    requests
      .filter { $0.url?.host == "graph.microsoft.com" || $0.url?.host == Self.uploadHost }
      .map { "\($0.httpMethod ?? "GET") \($0.url?.absoluteString ?? "")" }
  }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    requests.append(request)
    guard online else {
      throw URLError(.notConnectedToInternet)
    }
    guard let url = request.url else {
      throw URLError(.badURL)
    }
    switch url.host {
    case "login.microsoftonline.com":
      if holdsTokenRequests, Self.form(request.httpBody ?? Data())["grant_type"] == "refresh_token" {
        await withCheckedContinuation { heldTokenRequests.append($0) }
      }
      return token(request)
    case Self.uploadHost:
      return uploadChunk(request, url: url)
    default:
      guard let header = request.value(forHTTPHeaderField: "Authorization"),
        acceptedAccessTokens.contains(header.replacingOccurrences(of: "Bearer ", with: ""))
      else {
        return Self.json(401, ["error": ["code": "InvalidAuthenticationToken"]])
      }
      return graph(request, url: url)
    }
  }

  func releaseTokenRequests() {
    holdsTokenRequests = false
    let held = heldTokenRequests
    heldTokenRequests = []
    held.forEach { $0.resume() }
  }

  /// Lets the first held token request go and keeps holding the rest.
  func releaseOldestTokenRequest() {
    guard !heldTokenRequests.isEmpty else {
      return
    }
    heldTokenRequests.removeFirst().resume()
  }

  /// Stores the file; replacing one keeps its item id, as Graph does.
  func store(_ data: Data, at path: String) {
    if let existing = files[path] {
      files[path] = DriveFile(id: existing.id, data: data)
      return
    }
    issuedItems += 1
    files[path] = DriveFile(id: "item-\(issuedItems)", data: data)
  }

  private func token(_ request: URLRequest) -> HTTPResponse {
    let form = Self.form(request.httpBody ?? Data())
    tokenRequests.append(form)
    switch form["grant_type"] {
    case "authorization_code" where form["code"] == Self.authorizationCode && form["code_verifier"] != nil:
      return issueTokens()
    case "refresh_token" where refreshTokenIsValid && form["refresh_token"] == Self.refreshToken:
      return issueTokens()
    default:
      return Self.json(400, ["error": "invalid_grant", "error_description": "AADSTS70000"])
    }
  }

  private func issueTokens() -> HTTPResponse {
    issuedAccessTokens += 1
    let accessToken = "access-\(issuedAccessTokens)"
    acceptedAccessTokens.insert(accessToken)
    return Self.json(
      200,
      ["token_type": "Bearer", "access_token": accessToken, "refresh_token": Self.refreshToken, "expires_in": 3600]
    )
  }

  private func graph(_ request: URLRequest, url: URL) -> HTTPResponse {
    let address = url.absoluteString
    let method = request.httpMethod ?? "GET"
    if address.hasSuffix("/v1.0/me") {
      return Self.json(200, ["userPrincipalName": accountName, "displayName": "Jana Nováková"])
    }
    if let itemId = address.components(separatedBy: "/me/drive/items/").dropFirst().first, method == "DELETE" {
      guard let path = files.first(where: { $0.value.id == itemId })?.key else {
        return Self.json(404, ["error": ["code": "itemNotFound"]])
      }
      files[path] = nil
      return HTTPResponse(status: 204, body: Data())
    }
    guard let rest = address.components(separatedBy: "/me/drive/root:/").dropFirst().first else {
      return Self.json(400, ["error": ["code": "invalidRequest"]])
    }
    let parts = rest.components(separatedBy: ":")
    let path = parts[0].removingPercentEncoding ?? parts[0]
    let action = parts.count > 1 ? parts[1] : ""
    switch (method, action) {
    case ("PUT", let action) where action.hasPrefix("/content"):
      if let status = nextUploadStatus {
        nextUploadStatus = nil
        return Self.json(status, ["error": ["code": "nameAlreadyExists"]])
      }
      store(request.httpBody ?? Data(), at: path)
      return item(at: path, status: 201)
    case ("POST", "/createUploadSession"):
      let session = "https://\(Self.uploadHost)/session/\(uploadSessions.count + 1)"
      uploadSessions[session] = (path, 0, Data())
      return Self.json(200, ["uploadUrl": session])
    case ("GET", ""):
      return files[path] == nil ? Self.json(404, ["error": ["code": "itemNotFound"]]) : item(at: path, status: 200)
    case ("DELETE", ""):
      guard files[path] != nil else {
        return Self.json(404, ["error": ["code": "itemNotFound"]])
      }
      files[path] = nil
      return HTTPResponse(status: 204, body: Data())
    default:
      return Self.json(400, ["error": ["code": "invalidRequest"]])
    }
  }

  /// One chunk of an upload session: `Content-Range: bytes start-end/total`, no Authorization header.
  private func uploadChunk(_ request: URLRequest, url: URL) -> HTTPResponse {
    let address = url.absoluteString
    guard request.value(forHTTPHeaderField: "Authorization") == nil,
      var session = uploadSessions[address],
      let range = request.value(forHTTPHeaderField: "Content-Range"),
      let total = Int(range.components(separatedBy: "/").last ?? ""),
      let chunk = request.httpBody
    else {
      return Self.json(400, ["error": ["code": "invalidRequest"]])
    }
    session.total = total
    session.received.append(chunk)
    uploadSessions[address] = session
    guard session.received.count >= total else {
      return Self.json(202, ["nextExpectedRanges": ["\(session.received.count)-"]])
    }
    uploadSessions[address] = nil
    store(session.received, at: session.path)
    return item(at: session.path, status: 201)
  }

  private func item(at path: String, status: Int) -> HTTPResponse {
    let file = files[path]
    return Self.json(
      status,
      ["id": file?.id ?? "", "name": path.components(separatedBy: "/").last ?? "", "size": file?.data.count ?? 0]
    )
  }

  private static func json(_ status: Int, _ object: [String: Any]) -> HTTPResponse {
    let body = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    return HTTPResponse(status: status, body: body)
  }

  private static func form(_ body: Data) -> [String: String] {
    var form: [String: String] = [:]
    for pair in String(decoding: body, as: UTF8.self).components(separatedBy: "&") {
      let parts = pair.components(separatedBy: "=")
      guard parts.count == 2 else {
        continue
      }
      form[parts[0].removingPercentEncoding ?? parts[0]] = parts[1].removingPercentEncoding ?? parts[1]
    }
    return form
  }
}

/// The system sign-in sheet: answers like Microsoft's redirect back to the app.
@MainActor
final class FakeWebSignIn: WebSignIn {
  enum Answer {
    case code
    case cancelled
    case wrongState
  }

  var answer: Answer = .code
  private(set) var authorizationURLs: [URL] = []
  private(set) var callbackSchemes: [String] = []

  func authorize(at url: URL, callbackScheme: String) async throws -> URL {
    authorizationURLs.append(url)
    callbackSchemes.append(callbackScheme)
    let state = URLComponents(url: url, resolvingAgainstBaseURL: false)?
      .queryItems?.first { $0.name == "state" }?.value ?? ""
    switch answer {
    case .code:
      return URL(string: "\(callbackScheme)://auth?code=\(FakeMicrosoftCloud.authorizationCode)&state=\(state)")
        ?? url
    case .cancelled:
      throw StorageSignInError.cancelled
    case .wrongState:
      return URL(string: "\(callbackScheme)://auth?code=\(FakeMicrosoftCloud.authorizationCode)&state=other") ?? url
    }
  }
}

@MainActor
final class FakeTokenStore: TokenStore {
  var tokens: StoredTokens?
  private(set) var clears = 0

  func load() -> StoredTokens? {
    tokens
  }

  func save(_ tokens: StoredTokens) throws {
    self.tokens = tokens
  }

  func clear() {
    clears += 1
    tokens = nil
  }
}
