import Foundation

/// HTTP over `URLSession`.
@MainActor
final class URLSessionTransport: HTTPTransport {
  private let session: URLSession

  init(session: URLSession = .shared) {
    self.session = session
  }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    let (body, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw URLError(.badServerResponse)
    }
    return HTTPResponse(status: http.statusCode, body: body)
  }
}
