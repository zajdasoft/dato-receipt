import Foundation

/// A camera that hands back a photo straight away.
@MainActor
final class SampleCamera: CameraCapture {
  private let now: () -> Date

  init(now: @escaping () -> Date = Date.init) {
    self.now = now
  }

  func capturePhoto() async throws -> ScannedPage? {
    ScannedPage(id: UUID(), source: .camera, capturedAt: now(), lengthInCentimetres: nil)
  }
}
