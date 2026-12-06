import Foundation

/// A scanner the phone is set up with.
struct ScannerDevice: Hashable, Sendable {
  let maker: String
  let model: String

  var fullName: String {
    "\(maker) \(model)"
  }
}

/// Whether the phone can reach the scanner right now.
enum ScannerConnection: Hashable, Sendable {
  case connected
  case searching
  case notConnected
  /// This build cannot talk to the scanner yet.
  case notYetSupported
}

/// What the scanner is doing for the scan in progress.
enum ScannerActivity: Hashable, Sendable {
  case idle
  case connecting
  case waitingForPaper
  case scanning
}

/// Why a scan did not produce a receipt, in the kinds the user is told about.
enum ScanProblem: Error, Hashable, Sendable {
  /// Nothing answers at the scanner's address: the phone is not on its Wi-Fi, or it is off.
  case notReachable
  /// The scanner answered, then the connection broke.
  case connectionLost
  /// Another device holds the scanner.
  case busy
  case noPaper
  case paperJam
  case coverOpen
  /// Someone stopped the scan on the scanner itself.
  case cancelledOnScanner
  /// The scanner cannot scan the way the app asks.
  case unsupported
  /// The scanner reported a state the app does not know.
  case scannerTrouble
  /// The scanner sent something the app could not read.
  case unreadable

  /// Problems with the connection rather than with the paper: they go away
  /// once the scanner answers again.
  var isAboutTheConnection: Bool {
    switch self {
    case .notReachable, .connectionLost, .busy:
      true
    case .noPaper, .paperJam, .coverOpen, .cancelledOnScanner, .unsupported, .scannerTrouble, .unreadable:
      false
    }
  }
}

/// How a scan session ended.
enum ScanOutcome: Hashable, Sendable {
  case scanned
  case cancelled
  case problem(ScanProblem)
}

/// The recording of the latest scan sessions, kept so a failure on the phone can be analysed.
struct ScannerDiagnostics: Hashable, Sendable {
  /// A text file without receipt images, to be shared.
  let file: URL
  let recordedAt: Date
  /// How the latest session ended; `nil` when only the file from an earlier launch is known.
  let outcome: ScanOutcome?
}
