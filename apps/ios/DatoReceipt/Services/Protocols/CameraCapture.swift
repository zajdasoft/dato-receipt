import Foundation

/// Takes a photo of a receipt with the phone's camera.
@MainActor
protocol CameraCapture: AnyObject {
  /// Lets the user photograph a receipt; `nil` when they cancel.
  func capturePhoto() async throws -> ScannedPage?
}
