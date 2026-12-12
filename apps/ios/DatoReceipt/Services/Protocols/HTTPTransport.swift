import Foundation

/// An HTTP answer: the status code and the body.
struct HTTPResponse: Sendable {
  let status: Int
  let body: Data
}

/// Sends HTTP requests; `URLSessionTransport` on the phone, a fake service in tests.
@MainActor
protocol HTTPTransport: AnyObject {
  /// The answer to `request`, whatever its status; throws only when no answer came (offline, timeout).
  func send(_ request: URLRequest) async throws -> HTTPResponse
}
