import Foundation

/// The receipt scanner (R4: the app reaches it only through this protocol).
@MainActor
protocol ScannerService: AnyObject {
  /// The scanner the phone is set up with, if any.
  var device: ScannerDevice? { get }
  var connection: ScannerConnection { get }
  /// What the scan in progress is doing; `.idle` between scans.
  var activity: ScannerActivity { get }
  /// The address in use: the one typed in Nastavení, or the one found, e.g. `172.20.10.2`.
  var address: String { get }
  /// The address typed in Nastavení; `nil` while the scanner is found automatically.
  var manualAddress: String? { get }
  /// The recording of the latest scan sessions, once there is one.
  var diagnostics: ScannerDiagnostics? { get }

  /// Waits until paper is inserted and returns the scanned page. Throws a
  /// `ScanProblem` when the scanner cannot scan, and `CancellationError`
  /// when the calling task is cancelled.
  func scan() async throws -> ScannedPage

  /// Asks whether the scanner answers and updates `connection`; without a
  /// typed address, `search` says how far it looks.
  func checkConnection(_ search: ScannerSearch) async

  /// Uses `address` from now on, also after the app restarts; an empty one
  /// goes back to finding the scanner automatically.
  func changeAddress(_ address: String)
}

/// How far a connection check looks for a scanner found automatically.
enum ScannerSearch: Equatable, Sendable {
  /// The known addresses and the phone's networks: when a screen appears,
  /// on Skenovat and when the typed address changes.
  case full
  /// The known addresses every few seconds; the phone's networks only when
  /// they were last swept a minute ago or more.
  case periodic
}

/// A sample scanner that the user can feed with pretend paper. Only sample
/// implementations conform; a real scanner reacts to real paper.
@MainActor
protocol SamplePaperFeeding: AnyObject {
  /// Makes the scan that is waiting finish as if paper had gone through.
  func feedSamplePaper()
}
