import Foundation

/// Where a page came from.
enum CaptureSource: Hashable, Sendable {
  case scanner
  case camera
}

/// One captured receipt image: a scan or a photo. The image itself arrives
/// with the real scanner and camera; until then the app draws a sample receipt.
struct ScannedPage: Identifiable, Hashable, Sendable {
  let id: UUID
  let source: CaptureSource
  let capturedAt: Date
  /// The paper length the scanner measured; `nil` for photos.
  let lengthInCentimetres: Int?
}
