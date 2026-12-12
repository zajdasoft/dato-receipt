import Foundation
import Observation

/// The Epson DS-80W over Wi-Fi, through a `ScannerLink`. Without an address
/// typed in Nastavení the scanner is found by `ScannerDiscovery` — on its own
/// `DIRECT-…` Wi-Fi, on the iPhone's hotspot or on a shared Wi-Fi — and the
/// address where a session opened is remembered and tried first next time.
/// Every session is recorded, without receipt images, into a diagnostics
/// file the user can share.
@MainActor
@Observable
final class NetworkScanner: ScannerService {
  static let defaultAddress = NetworkScannerDiscovery.wifiDirectAddress
  /// The last address where a session opened (build 12 kept the address in use here).
  static let rememberedAddressKey = "scanner.address"
  /// The address typed in Nastavení; none means the scanner is found automatically.
  static let manualAddressKey = "scanner.manualAddress"
  static let diagnosticsFileName = "scanner-diagnostics.txt"
  /// The diagnostics file keeps the latest sessions up to about this size.
  static let diagnosticsLimit = 2_000_000
  /// How long a session waits after a connection check before it connects:
  /// a scanner just probed over the network needs a moment (SANE's epsonds
  /// backend waits a second too).
  static let probeSettleTime: Duration = .seconds(1)
  /// With no scanner answering, periodic checks sweep the phone's networks at most this often (seconds).
  static let periodicSweepInterval: TimeInterval = 60

  private(set) var device: ScannerDevice? = ScannerDevice(maker: "Epson", model: "DS-80W")
  private(set) var connection: ScannerConnection = .searching
  private(set) var activity: ScannerActivity = .idle
  private(set) var address: String
  private(set) var manualAddress: String?
  private(set) var diagnostics: ScannerDiagnostics?

  @ObservationIgnored private let link: any ScannerLink
  @ObservationIgnored private let discovery: any ScannerDiscovery
  @ObservationIgnored private let settings: UserDefaults
  @ObservationIgnored private let diagnosticsFolder: URL
  @ObservationIgnored private let capturesFolder: URL
  @ObservationIgnored private let appVersion: String
  @ObservationIgnored private let now: () -> Date
  /// The connection check in flight: a scan waits for it, so the probe's
  /// connection never overlaps a session.
  @ObservationIgnored private var probe: Task<String?, Never>?
  @ObservationIgnored private var lastProbeEnded: ContinuousClock.Instant?
  /// When the phone's networks were last swept.
  @ObservationIgnored private var lastSweep: Date?

  init(
    link: any ScannerLink,
    discovery: any ScannerDiscovery,
    settings: UserDefaults,
    diagnosticsFolder: URL,
    capturesFolder: URL,
    appVersion: String,
    now: @escaping () -> Date = Date.init
  ) {
    self.link = link
    self.discovery = discovery
    self.settings = settings
    self.diagnosticsFolder = diagnosticsFolder
    self.capturesFolder = capturesFolder
    self.appVersion = appVersion
    self.now = now
    let manual = settings.string(forKey: Self.manualAddressKey)
    manualAddress = manual
    address = manual ?? settings.string(forKey: Self.rememberedAddressKey) ?? Self.defaultAddress
    diagnostics = Self.earlierDiagnostics(in: diagnosticsFolder)
  }

  private var diagnosticsFile: URL {
    diagnosticsFolder.appendingPathComponent(Self.diagnosticsFileName)
  }

  func scan() async throws -> ScannedPage {
    let startedAt = now()
    activity = .connecting
    defer { activity = .idle }
    var answered = connection == .connected
    if let probe, let found = await probe.value {
      answered = true
      if manualAddress == nil {
        address = found
      }
    }
    if manualAddress == nil, !answered {
      lastSweep = now()
      if let found = await discovery.find(remembered: address, sweepingNetworks: true) {
        address = found
      }
      lastProbeEnded = .now
      try Task.checkCancellation()
    }
    let session = link.session(address: address)
    let sessionAddress = address
    if let lastProbeEnded {
      let settled = lastProbeEnded.advanced(by: Self.probeSettleTime)
      if settled > .now {
        try await Task.sleep(until: settled, clock: .continuous)
      }
    }
    do {
      let image = try await withTaskCancellationHandler {
        try await run(session, at: sessionAddress)
      } onCancel: {
        session.cancel()
      }
      await Self.inBackground { session.finish() }
      let page = try savePage(image, capturedAt: now())
      record(session, address: sessionAddress, startedAt: startedAt, outcome: .scanned, detail: nil)
      return page
    } catch ScannerLinkFailure.problem(let problem, let detail) {
      await Self.inBackground { session.finish() }
      if problem == .notReachable {
        connection = .notConnected
      }
      record(session, address: sessionAddress, startedAt: startedAt, outcome: .problem(problem), detail: detail)
      throw problem
    } catch ScannerLinkFailure.cancelled {
      await Self.inBackground { session.finish() }
      record(session, address: sessionAddress, startedAt: startedAt, outcome: .cancelled, detail: nil)
      throw CancellationError()
    } catch is CancellationError {
      await Self.inBackground { session.finish() }
      record(session, address: sessionAddress, startedAt: startedAt, outcome: .cancelled, detail: nil)
      throw CancellationError()
    } catch {
      await Self.inBackground { session.finish() }
      record(session, address: sessionAddress, startedAt: startedAt, outcome: .problem(.unreadable), detail: "\(error)")
      throw ScanProblem.unreadable
    }
  }

  /// Checks only between sessions, one check at a time. Without a typed
  /// address it searches, and a scanner found becomes the address to use;
  /// a periodic check sweeps the phone's networks at most once a minute.
  func checkConnection(_ search: ScannerSearch) async {
    guard activity == .idle, probe == nil else {
      return
    }
    let link = link
    let discovery = discovery
    let probed = address
    let manual = manualAddress
    let sweeping = manual == nil && self.sweepsNetworks(for: search)
    if sweeping {
      lastSweep = now()
    }
    let check = Task.detached { () -> String? in
      guard manual == nil else {
        return link.isReachable(address: probed) ? probed : nil
      }
      return await discovery.find(remembered: probed, sweepingNetworks: sweeping)
    }
    probe = check
    let found = await check.value
    probe = nil
    lastProbeEnded = .now
    guard activity == .idle, manual == manualAddress, probed == address || manual == nil else {
      return
    }
    if let found {
      address = found
    }
    connection = found == nil ? .notConnected : .connected
  }

  private func sweepsNetworks(for search: ScannerSearch) -> Bool {
    guard search == .periodic, let lastSweep else {
      return true
    }
    return now().timeIntervalSince(lastSweep) >= Self.periodicSweepInterval
  }

  /// A typed address is used from now on; an empty one goes back to finding the scanner.
  func changeAddress(_ address: String) {
    let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
    let manual = trimmed.isEmpty ? nil : trimmed
    guard manual != manualAddress else {
      return
    }
    manualAddress = manual
    if let manual {
      self.address = manual
      settings.set(manual, forKey: Self.manualAddressKey)
    } else {
      settings.removeObject(forKey: Self.manualAddressKey)
      self.address = settings.string(forKey: Self.rememberedAddressKey) ?? Self.defaultAddress
    }
    connection = .searching
  }

  private func run(_ session: any ScannerLinkSession, at sessionAddress: String) async throws -> ScannedImage {
    try await Self.blocking { try session.open() }
    connection = .connected
    if manualAddress == nil {
      settings.set(sessionAddress, forKey: Self.rememberedAddressKey)
    }
    if let product = session.product, !product.isEmpty {
      device = ScannerDevice(maker: "Epson", model: product)
    }
    activity = .waitingForPaper
    try await Self.blocking { try session.waitForPaper() }
    activity = .scanning
    return try await Self.blocking { try session.scan() }
  }

  private func savePage(_ image: ScannedImage, capturedAt: Date) throws -> ScannedPage {
    let id = UUID()
    let folder = capturesFolder.appendingPathComponent(id.uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appendingPathComponent("scan.jpg")
    try image.jpeg.write(to: file, options: .atomic)
    return ScannedPage(
      id: id,
      source: .scanner,
      capturedAt: capturedAt,
      lengthInCentimetres: Self.lengthInCentimetres(of: image),
      imageFiles: [file]
    )
  }

  private static func lengthInCentimetres(of image: ScannedImage) -> Int? {
    guard image.resolution > 0 else {
      return nil
    }
    return Int((Double(image.height) / Double(image.resolution) * 2.54).rounded())
  }

  /// Puts this session in front of the earlier ones in the diagnostics file.
  private func record(
    _ session: any ScannerLinkSession,
    address: String,
    startedAt: Date,
    outcome: ScanOutcome,
    detail: String?
  ) {
    let recordedAt = now()
    let lines = [
      "Session \(startedAt.ISO8601Format()) – \(recordedAt.ISO8601Format())",
      "App \(appVersion), scanner at \(address), model \(session.product ?? "unknown")",
      "Outcome: \(Self.describe(outcome))" + (detail.map { " – \($0)" } ?? ""),
      "",
      session.recording(),
    ]
    let entry = lines.joined(separator: "\n") + "\n\n"
    let earlier = (try? String(contentsOf: diagnosticsFile, encoding: .utf8)) ?? ""
    let room = max(0, Self.diagnosticsLimit - entry.utf8.count)
    let text = entry + String(decoding: earlier.utf8.prefix(room), as: UTF8.self)
    do {
      try FileManager.default.createDirectory(at: diagnosticsFolder, withIntermediateDirectories: true)
      try Data(text.utf8).write(to: diagnosticsFile, options: .atomic)
      diagnostics = ScannerDiagnostics(file: diagnosticsFile, recordedAt: recordedAt, outcome: outcome)
    } catch {
      diagnostics = nil
    }
  }

  private static func describe(_ outcome: ScanOutcome) -> String {
    switch outcome {
    case .scanned:
      "scanned"
    case .cancelled:
      "cancelled"
    case .problem(let problem):
      "\(problem)"
    }
  }

  private static func earlierDiagnostics(in folder: URL) -> ScannerDiagnostics? {
    let file = folder.appendingPathComponent(diagnosticsFileName)
    guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path) else {
      return nil
    }
    let modified = attributes[.modificationDate] as? Date ?? Date()
    return ScannerDiagnostics(file: file, recordedAt: modified, outcome: nil)
  }

  /// Runs a blocking link call on a background thread.
  nonisolated private static func blocking<Value: Sendable>(
    _ work: @escaping @Sendable () throws -> Value
  ) async throws -> Value {
    try await withCheckedThrowingContinuation { continuation in
      DispatchQueue.global(qos: .userInitiated).async {
        continuation.resume(with: Result { try work() })
      }
    }
  }

  nonisolated private static func inBackground<Value: Sendable>(
    _ work: @escaping @Sendable () -> Value
  ) async -> Value {
    await withCheckedContinuation { continuation in
      DispatchQueue.global(qos: .userInitiated).async {
        continuation.resume(returning: work())
      }
    }
  }
}
