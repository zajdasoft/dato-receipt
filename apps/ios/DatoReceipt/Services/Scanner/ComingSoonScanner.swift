import Foundation

/// The scanner in builds that cannot talk to the DS-80W yet: shown as
/// "Připravujeme", it never scans.
@MainActor
final class ComingSoonScanner: ScannerService {
  let device: ScannerDevice? = ScannerDevice(maker: "Epson", model: "DS-80W")
  let connection: ScannerConnection = .notYetSupported

  func scan() async throws -> ScannedPage {
    throw ScannerError.notYetSupported
  }
}

enum ScannerError: Error {
  case notYetSupported
}
