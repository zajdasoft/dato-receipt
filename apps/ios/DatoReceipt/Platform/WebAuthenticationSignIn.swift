import AuthenticationServices
import UIKit

/// The system sign-in sheet (`ASWebAuthenticationSession`): shows the
/// provider's sign-in page over the app and returns the redirect back to the
/// app's scheme. It shares Safari's cookies, so a Microsoft account already
/// signed in there is offered.
@MainActor
final class WebAuthenticationSignIn: NSObject, WebSignIn, ASWebAuthenticationPresentationContextProviding {
  private var session: ASWebAuthenticationSession?

  func authorize(at url: URL, callbackScheme: String) async throws -> URL {
    defer { session = nil }
    return try await withCheckedThrowingContinuation { continuation in
      let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { callback, error in
        if let callback {
          continuation.resume(returning: callback)
        } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
          continuation.resume(throwing: StorageSignInError.cancelled)
        } else {
          continuation.resume(throwing: error ?? StorageSignInError.cancelled)
        }
      }
      session.presentationContextProvider = self
      session.prefersEphemeralWebBrowserSession = false
      self.session = session
      if !session.start() {
        continuation.resume(throwing: StorageSignInError.cancelled)
      }
    }
  }

  nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    MainActor.assumeIsolated {
      let windows = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows)
      return windows.first { $0.isKeyWindow } ?? windows.first ?? ASPresentationAnchor()
    }
  }
}
