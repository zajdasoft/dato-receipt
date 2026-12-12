import Foundation

/// The scanner protocol as blocking calls, implemented over the Rust bridge
/// (`BridgeScannerLink`) and by a fake in tests (R4). `NetworkScanner` calls
/// it off the main actor.
protocol ScannerLink: Sendable {
  /// Whether something accepts a connection at the scanner's address.
  func isReachable(address: String) -> Bool
  /// The same within `timeout`, for searching many addresses quickly.
  func isReachable(address: String, timeout: Duration) -> Bool
  /// A new session with the scanner at `address`; nothing is sent until `open`.
  func session(address: String) -> any ScannerLinkSession
}

/// One session with the scanner. Every call but `cancel` blocks; `cancel`
/// may be called from any thread while `waitForPaper` blocks. Calls throw
/// `ScannerLinkFailure`.
protocol ScannerLinkSession: AnyObject, Sendable {
  /// Connects, locks the scanner and reads what it can do.
  func open() throws
  /// The scanner's model as it reports it, once open.
  var product: String? { get }
  func waitForPaper() throws
  func scan() throws -> ScannedImage
  /// Releases the scanner; safe after a problem and more than once.
  func finish()
  func cancel()
  /// Every exchange of the session so far, without image data.
  func recording() -> String
}

/// A receipt as the scanner delivered it, cut to the paper.
struct ScannedImage: Sendable {
  let jpeg: Data
  let width: Int
  let height: Int
  /// Dots per inch.
  let resolution: Int
}

/// Why a link call did not finish.
enum ScannerLinkFailure: Error, Equatable, Sendable {
  case cancelled
  /// `detail` is the technical cause, for the diagnostic recording only.
  case problem(ScanProblem, detail: String)
}
