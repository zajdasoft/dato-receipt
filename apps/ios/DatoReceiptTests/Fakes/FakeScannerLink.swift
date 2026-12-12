import Foundation
@testable import DatoReceipt

/// A scanner link that answers from memory, in place of the Rust bridge (R4).
final class FakeScannerLink: ScannerLink, @unchecked Sendable {
  private let lock = NSLock()
  private var _reachable = true
  private var _upcoming: [FakeScannerLinkSession] = []
  private var _sessions: [FakeScannerLinkSession] = []
  private var _probedAddresses: [String] = []
  private var _probeGate: DispatchSemaphore?
  private var _answering: Set<String>?
  private var _probeTimeouts: [Duration] = []
  /// "probe started", "probe ended" and each session's "open", in order.
  let events = FakeEventLog()

  /// When set, a connection check waits for a signal before it answers.
  var probeGate: DispatchSemaphore? {
    get { lock.withLock { _probeGate } }
    set { lock.withLock { _probeGate = newValue } }
  }

  var reachable: Bool {
    get { lock.withLock { _reachable } }
    set { lock.withLock { _reachable = newValue } }
  }

  /// The sessions handed out next, in order; a default session once empty.
  var upcoming: [FakeScannerLinkSession] {
    get { lock.withLock { _upcoming } }
    set { lock.withLock { _upcoming = newValue } }
  }

  var sessions: [FakeScannerLinkSession] {
    lock.withLock { _sessions }
  }

  var probedAddresses: [String] {
    lock.withLock { _probedAddresses }
  }

  /// When set, only these addresses answer; otherwise `reachable` decides for every address.
  var answering: Set<String>? {
    get { lock.withLock { _answering } }
    set { lock.withLock { _answering = newValue } }
  }

  /// The timeout of every check, in the order they ended.
  var probeTimeouts: [Duration] {
    lock.withLock { _probeTimeouts }
  }

  func isReachable(address: String) -> Bool {
    isReachable(address: address, timeout: .seconds(2))
  }

  func isReachable(address: String, timeout: Duration) -> Bool {
    events.append("probe started")
    probeGate?.wait()
    events.append("probe ended")
    return lock.withLock {
      _probedAddresses.append(address)
      _probeTimeouts.append(timeout)
      return _answering.map { $0.contains(address) } ?? _reachable
    }
  }

  func session(address: String) -> any ScannerLinkSession {
    lock.withLock {
      let session = _upcoming.isEmpty ? FakeScannerLinkSession() : _upcoming.removeFirst()
      session.address = address
      session.events = events
      _sessions.append(session)
      return session
    }
  }
}

/// One scripted session. Configure it before the scan starts.
final class FakeScannerLinkSession: ScannerLinkSession, @unchecked Sendable {
  static let receipt = ScannedImage(jpeg: Data("receipt jpeg".utf8), width: 945, height: 3900, resolution: 300)

  var openFailure: ScannerLinkFailure?
  var waitFailure: ScannerLinkFailure?
  /// Blocks `waitForPaper` until `cancel()`, as a real feeder without paper.
  var waitsForCancel = false
  var scanResult: Result<ScannedImage, ScannerLinkFailure> = .success(FakeScannerLinkSession.receipt)
  var product: String? = "DS-80W"
  var recordingText = "> 1c58 1\n< 06\n"

  private let lock = NSLock()
  private var _events: FakeEventLog?
  private var _address = ""
  private var _cancelled = false
  private var _finishes = 0

  var address: String {
    get { lock.withLock { _address } }
    set { lock.withLock { _address = newValue } }
  }

  var events: FakeEventLog? {
    get { lock.withLock { _events } }
    set { lock.withLock { _events = newValue } }
  }

  var cancelled: Bool {
    lock.withLock { _cancelled }
  }

  var finishes: Int {
    lock.withLock { _finishes }
  }

  func open() throws {
    events?.append("open")
    if let openFailure {
      throw openFailure
    }
  }

  func waitForPaper() throws {
    if waitsForCancel {
      while !cancelled {
        Thread.sleep(forTimeInterval: 0.005)
      }
      throw ScannerLinkFailure.cancelled
    }
    if let waitFailure {
      throw waitFailure
    }
  }

  func scan() throws -> ScannedImage {
    try scanResult.get()
  }

  func finish() {
    lock.withLock { _finishes += 1 }
  }

  func cancel() {
    lock.withLock { _cancelled = true }
  }

  func recording() -> String {
    recordingText
  }
}

/// What happened across threads, in order.
final class FakeEventLog: @unchecked Sendable {
  private let lock = NSLock()
  private var _entries: [String] = []

  var entries: [String] {
    lock.withLock { _entries }
  }

  func append(_ entry: String) {
    lock.withLock { _entries.append(entry) }
  }
}
