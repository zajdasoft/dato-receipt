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
