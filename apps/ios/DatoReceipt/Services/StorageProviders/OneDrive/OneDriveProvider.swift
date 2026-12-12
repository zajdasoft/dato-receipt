import Foundation
import Observation

extension StorageProviderID {
  static let oneDrive = StorageProviderID(rawValue: "onedrive")
}

/// OneDrive through Microsoft Graph. Files go to
/// `/me/drive/root:/<folder>/<name>.pdf` (its folder template; each path segment
/// URL-encoded; Graph creates the folders); up to 4 MB in one PUT, larger
/// files through an upload session. A 2xx with the drive item is a confirmed
/// copy off the phone (R1), and the item id becomes the receipt's reference.
/// Asked later, a file counts as stored only when it is the item this
/// reference names; a file at the path that no upload of this version
/// answered for (another phone, a lost answer) is `.missing`, so it is
/// uploaded again.
/// An expired access token is refreshed and the request sent once more.
/// Offline or signed out, uploads throw and `ReceiptLibrary` keeps the
/// receipt waiting until `status(of:)` can ask again.
@MainActor
@Observable
final class OneDriveProvider: StorageProvider {
  static let simpleUploadLimit = 4 * 1024 * 1024
  /// Upload-session chunks must be multiples of 320 KiB.
  static let uploadChunkSize = 10 * 320 * 1024
  static let graphRoot = "https://graph.microsoft.com/v1.0"

  let id = StorageProviderID.oneDrive
  let name = LocalizedStringResource("storage.oneDrive.name")
  let symbolName = "cloud"
  let capabilities: StorageCapabilities = [.needsSignIn, .confirmsStorage, .deletes]
  private(set) var isReady: Bool
  private(set) var account: String?

  @ObservationIgnored private let microsoft: MicrosoftSignIn
  @ObservationIgnored private let transport: any HTTPTransport

  init(signIn: MicrosoftSignIn, transport: any HTTPTransport) {
    microsoft = signIn
    self.transport = transport
    isReady = signIn.isSignedIn
    account = signIn.account
  }

  var summary: LocalizedStringResource {
    if let account {
      return LocalizedStringResource("storage.account \(account)")
    }
    return isReady ? LocalizedStringResource("storage.signedIn") : LocalizedStringResource("storage.signedOut")
  }

  func signIn() async throws {
    try await microsoft.signIn()
    microsoft.remember(account: try? await accountName())
    updateSignInState()
  }

  func signOut() async {
    microsoft.signOut()
    updateSignInState()
  }

  func upload(_ pdf: Data, to file: RemoteFile) async throws -> UploadResult {
    let response: HTTPResponse
    if pdf.count <= Self.simpleUploadLimit {
      response = try await authorized(
        "PUT",
        path: "/me/drive/root:/\(Self.encodedPath(of: file)):/content",
        body: pdf,
        contentType: "application/pdf"
      )
    } else {
      response = try await uploadInSession(pdf, to: file)
    }
    switch response.status {
    case 200, 201:
      let item = try JSONDecoder().decode(DriveItem.self, from: response.body)
      return UploadResult(outcome: .stored, reference: item.id)
    case 409, 423:
      return UploadResult(outcome: .pending, reference: nil)
    default:
      throw OneDriveError.unexpectedStatus(response.status)
    }
  }

  func status(of file: RemoteFile) async -> RemoteFileStatus {
    guard isReady, let response = try? await authorized("GET", path: "/me/drive/root:/\(Self.encodedPath(of: file))") else {
      return .pending
    }
    switch response.status {
    case 200:
      guard let reference = file.reference,
        let item = try? JSONDecoder().decode(DriveItem.self, from: response.body),
        item.id == reference
      else {
        return .missing
      }
      return .stored
    case 404:
      return .missing
    default:
      return .pending
    }
  }

  func delete(_ file: RemoteFile) async throws {
    let path = file.reference.map { "/me/drive/items/\(Self.encoded($0))" } ?? "/me/drive/root:/\(Self.encodedPath(of: file))"
    let response = try await authorized("DELETE", path: path)
    guard [200, 204, 404].contains(response.status) else {
      throw OneDriveError.unexpectedStatus(response.status)
    }
  }

  /// `Účtenky/2026/12/a.pdf` with every segment percent-encoded: `%C3%9A%C4%8Dtenky/2026/12/a.pdf`.
  static func encodedPath(of file: RemoteFile) -> String {
    (file.folder + [file.name]).map(encoded).joined(separator: "/")
  }

  private static func encoded(_ segment: String) -> String {
    segment.addingPercentEncoding(withAllowedCharacters: MicrosoftSignIn.unreserved) ?? segment
  }

  /// Sends a Graph request with the access token; on 401 refreshes the token and sends it once more.
  private func authorized(_ method: String, path: String, body: Data? = nil, contentType: String? = nil) async throws -> HTTPResponse {
    defer { updateSignInState() }
    guard let url = URL(string: Self.graphRoot + path) else {
      throw OneDriveError.unexpectedAnswer
    }
    let token = try await microsoft.accessToken()
    let response = try await transport.send(Self.request(method, url: url, token: token, body: body, contentType: contentType))
    guard response.status == 401 else {
      return response
    }
    let fresh = try await microsoft.accessToken(refresh: true)
    return try await transport.send(Self.request(method, url: url, token: fresh, body: body, contentType: contentType))
  }

  /// Creates an upload session and sends the file in chunks; the chunk
  /// requests go to Graph's upload URL without the access token.
  private func uploadInSession(_ pdf: Data, to file: RemoteFile) async throws -> HTTPResponse {
    let created = try await authorized(
      "POST",
      path: "/me/drive/root:/\(Self.encodedPath(of: file)):/createUploadSession",
      body: Data(#"{"item":{"@microsoft.graph.conflictBehavior":"replace"}}"#.utf8),
      contentType: "application/json"
    )
    guard created.status == 200 else {
      return created
    }
    let session = try JSONDecoder().decode(UploadSession.self, from: created.body)
    guard let uploadURL = URL(string: session.uploadUrl) else {
      throw OneDriveError.unexpectedAnswer
    }
    var start = 0
    var last = created
    while start < pdf.count {
      let end = min(start + Self.uploadChunkSize, pdf.count)
      var request = URLRequest(url: uploadURL, timeoutInterval: 120)
      request.httpMethod = "PUT"
      request.setValue("bytes \(start)-\(end - 1)/\(pdf.count)", forHTTPHeaderField: "Content-Range")
      request.httpBody = pdf.subdata(in: start..<end)
      last = try await transport.send(request)
      guard [200, 201, 202].contains(last.status) else {
        return last
      }
      start = end
    }
    return last
  }

  private func accountName() async throws -> String? {
    let response = try await authorized("GET", path: "/me")
    guard response.status == 200 else {
      return nil
    }
    let me = try JSONDecoder().decode(Me.self, from: response.body)
    return me.userPrincipalName ?? me.mail ?? me.displayName
  }

  private func updateSignInState() {
    if isReady != microsoft.isSignedIn {
      isReady = microsoft.isSignedIn
    }
    if account != microsoft.account {
      account = microsoft.account
    }
  }

  private static func request(_ method: String, url: URL, token: String, body: Data?, contentType: String?) -> URLRequest {
    var request = URLRequest(url: url, timeoutInterval: body == nil ? 30 : 120)
    request.httpMethod = method
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    if let contentType {
      request.setValue(contentType, forHTTPHeaderField: "Content-Type")
    }
    request.httpBody = body
    return request
  }

  private struct DriveItem: Decodable {
    let id: String
  }

  private struct UploadSession: Decodable {
    let uploadUrl: String
  }

  private struct Me: Decodable {
    let userPrincipalName: String?
    let mail: String?
    let displayName: String?
  }
}

enum OneDriveError: Error, Equatable {
  case unexpectedStatus(Int)
  case unexpectedAnswer
}
