import Foundation

/// Where a capture came from.
enum CaptureSource: String, Hashable, Sendable, Codable {
  case scanner
  case camera
}

/// One captured receipt: a scan, or one or more photos of a long receipt. The
/// images are files on the phone, referenced here so routes and the history
/// never carry image bytes. Sample captures have no images; the app draws a
/// sample receipt for them.
struct ScannedPage: Identifiable, Hashable, Sendable, Codable {
  let id: UUID
  let source: CaptureSource
  let capturedAt: Date
  /// The paper length the scanner measured; `nil` for photos.
  let lengthInCentimetres: Int?
  /// The captured images in order, as files in the app's temporary folder.
  var imageFiles: [URL] = []
}
