import Foundation

/// The receipt scanner (R4: the app reaches it only through this protocol).
@MainActor
protocol ScannerService: AnyObject {
  /// The scanner the phone is set up with, if any.
  var device: ScannerDevice? { get }
  var connection: ScannerConnection { get }

  /// Waits until paper is inserted and returns the scanned page. Throws
  /// `CancellationError` when the calling task is cancelled.
  func scan() async throws -> ScannedPage
}

/// A sample scanner that the user can feed with pretend paper. Only sample
/// implementations conform; a real scanner reacts to real paper.
@MainActor
protocol SamplePaperFeeding: AnyObject {
  /// Makes the scan that is waiting finish as if paper had gone through.
  func feedSamplePaper()
}
