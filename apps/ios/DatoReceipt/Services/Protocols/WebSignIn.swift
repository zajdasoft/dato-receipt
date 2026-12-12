import Foundation

/// The system's sign-in sheet for a web account: opens `url` and returns the
/// address the service redirects back to on `callbackScheme`.
@MainActor
protocol WebSignIn: AnyObject {
  /// Throws `StorageSignInError.cancelled` when the user closes the sheet.
  func authorize(at url: URL, callbackScheme: String) async throws -> URL
}
