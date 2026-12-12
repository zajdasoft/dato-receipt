import Foundation
import ScannerBridge

/// The scanner link over the Rust protocol (`crates/scanner-ffi` through
/// UniFFI). The only place that sees the bridge's types.
struct BridgeScannerLink: ScannerLink {
  static let reachabilityTimeoutMilliseconds: UInt32 = 2000

  func isReachable(address: String) -> Bool {
    scannerIsReachable(address: address, timeoutMilliseconds: Self.reachabilityTimeoutMilliseconds)
  }

  func isReachable(address: String, timeout: Duration) -> Bool {
    let (seconds, attoseconds) = timeout.components
    let milliseconds = seconds * 1000 + attoseconds / 1_000_000_000_000_000
    return scannerIsReachable(address: address, timeoutMilliseconds: UInt32(clamping: max(1, milliseconds)))
  }

  func session(address: String) -> any ScannerLinkSession {
    BridgeScannerSession(session: ScanSession(address: address))
  }
}

final class BridgeScannerSession: ScannerLinkSession {
  private let session: ScanSession

  init(session: ScanSession) {
    self.session = session
  }

  var product: String? {
    session.product()
  }

  func open() throws {
    try translatingProblems { try session.open() }
  }

  func waitForPaper() throws {
    try translatingProblems { try session.waitForPaper() }
  }

  func scan() throws -> ScannedImage {
    let receipt = try translatingProblems { try session.scan() }
    return ScannedImage(
      jpeg: receipt.jpeg,
      width: Int(receipt.width),
      height: Int(receipt.height),
      resolution: Int(receipt.resolution)
    )
  }

  func finish() {
    session.finish()
  }

  func cancel() {
    session.cancel()
  }

  func recording() -> String {
    session.recording()
  }

  private func translatingProblems<Value>(_ call: () throws -> Value) throws -> Value {
    do {
      return try call()
    } catch let problem as ScannerProblem {
      throw Self.failure(for: problem)
    } catch {
      throw ScannerLinkFailure.problem(.unreadable, detail: "\(error)")
    }
  }

  static func failure(for problem: ScannerProblem) -> ScannerLinkFailure {
    switch problem {
    case .NotReachable(let detail):
      .problem(.notReachable, detail: detail)
    case .ConnectionLost(let detail):
      .problem(.connectionLost, detail: detail)
    case .Busy:
      .problem(.busy, detail: "\(problem)")
    case .StillBusy:
      .problem(.stillBusy, detail: "\(problem)")
    case .NoPaper:
      .problem(.noPaper, detail: "\(problem)")
    case .PaperJam:
      .problem(.paperJam, detail: "\(problem)")
    case .CoverOpen:
      .problem(.coverOpen, detail: "\(problem)")
    case .CancelledOnScanner:
      .problem(.cancelledOnScanner, detail: "\(problem)")
    case .Cancelled:
      .cancelled
    case .Unsupported(let detail):
      .problem(.unsupported, detail: detail)
    case .ScannerReport(let detail):
      .problem(.scannerTrouble, detail: detail)
    case .Unreadable(let detail):
      .problem(.unreadable, detail: detail)
    case .NotOpen:
      .problem(.unreadable, detail: "\(problem)")
    }
  }
}
