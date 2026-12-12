import XCTest
@testable import DatoReceipt

@MainActor
final class NetworkScannerTests: XCTestCase {
  private let folder = FileManager.default.temporaryDirectory
    .appendingPathComponent("NetworkScannerTests-\(UUID().uuidString)", isDirectory: true)
  private let settings = UserDefaults(suiteName: "NetworkScannerTests-\(UUID().uuidString)") ?? .standard
  private let link = FakeScannerLink()
  private var interfaces: [NetworkInterface] = []
  private let clock = TestClock(TestData.saturdayEvening)

  private func makeScanner() -> NetworkScanner {
    NetworkScanner(
      link: link,
      discovery: NetworkScannerDiscovery(link: link, interfaces: FakeNetworkInterfaces(interfaces)),
      settings: settings,
      diagnosticsFolder: folder.appendingPathComponent("Diagnostics", isDirectory: true),
      capturesFolder: folder.appendingPathComponent("Captures", isDirectory: true),
      appVersion: "0.3.0",
      now: { [clock] in clock.now }
    )
  }

  private func diagnosticsText(of scanner: NetworkScanner) throws -> String {
    let file = try XCTUnwrap(scanner.diagnostics?.file)
    return try String(contentsOf: file, encoding: .utf8)
  }

  func testTheScannerStartsAtItsWifiDirectAddress() {
    XCTAssertEqual(makeScanner().address, "192.168.223.1")
  }

  func testAScanSavesTheReceiptImageAsAFileAndMeasuresItsLength() async throws {
    let scanner = makeScanner()

    let page = try await scanner.scan()

    XCTAssertEqual(page.source, .scanner)
    XCTAssertEqual(page.capturedAt, TestData.saturdayEvening)
    XCTAssertEqual(page.lengthInCentimetres, 33)
    XCTAssertEqual(page.imageFiles.count, 1)
    XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(page.imageFiles.first)), FakeScannerLinkSession.receipt.jpeg)
    XCTAssertEqual(scanner.activity, .idle)
    XCTAssertEqual(scanner.connection, .connected)
    XCTAssertEqual(scanner.device?.model, "DS-80W")
    XCTAssertEqual(link.sessions.first?.address, "192.168.223.1")
    XCTAssertEqual(link.sessions.first?.finishes, 1)
    XCTAssertEqual(scanner.diagnostics?.outcome, .scanned)
  }

  func testAnUnreachableScannerSaysSoAndLeavesARecording() async throws {
    let session = FakeScannerLinkSession()
    session.openFailure = .problem(.notReachable, detail: "192.168.223.1:1865: timed out")
    link.upcoming = [session]
    let scanner = makeScanner()

    do {
      _ = try await scanner.scan()
      XCTFail("the scanner is not reachable")
    } catch {
      XCTAssertEqual(error as? ScanProblem, .notReachable)
    }

    XCTAssertEqual(scanner.connection, .notConnected)
    XCTAssertEqual(scanner.activity, .idle)
    XCTAssertEqual(scanner.diagnostics?.outcome, .problem(.notReachable))
    XCTAssertTrue(try diagnosticsText(of: scanner).contains("timed out"))
  }

  func testAFailedScanLeavesTheSessionRecordingAndReleasesTheScanner() async throws {
    let session = FakeScannerLinkSession()
    session.scanResult = .failure(.problem(.paperJam, detail: "ADF PJ"))
    session.recordingText = "> 494d47207830303030303030 64\n< 494d4720\n"
    link.upcoming = [session]
    let scanner = makeScanner()

    do {
      _ = try await scanner.scan()
      XCTFail("the paper is jammed")
    } catch {
      XCTAssertEqual(error as? ScanProblem, .paperJam)
    }

    XCTAssertEqual(session.finishes, 1)
    XCTAssertEqual(scanner.diagnostics?.outcome, .problem(.paperJam))
    let text = try diagnosticsText(of: scanner)
    XCTAssertTrue(text.contains("494d47207830303030303030"), text)
    XCTAssertTrue(text.contains("192.168.223.1"), text)
    XCTAssertTrue(text.contains("0.3.0"), text)
  }

  func testCancellingTheScanStopsTheWaitForPaperAndReleasesTheScanner() async throws {
    let session = FakeScannerLinkSession()
    session.waitsForCancel = true
    link.upcoming = [session]
    let scanner = makeScanner()

    let scan = Task { try await scanner.scan() }
    while scanner.activity != .waitingForPaper {
      try await Task.sleep(for: .milliseconds(5))
    }
    scan.cancel()

    do {
      _ = try await scan.value
      XCTFail("the scan was cancelled")
    } catch {
      XCTAssertTrue(error is CancellationError, "\(error)")
    }
    XCTAssertTrue(session.cancelled)
    XCTAssertEqual(session.finishes, 1)
    XCTAssertEqual(scanner.activity, .idle)
  }

  func testTheDiagnosticsKeepEarlierSessionsNewestFirst() async throws {
    let jammed = FakeScannerLinkSession()
    jammed.scanResult = .failure(.problem(.paperJam, detail: "first session"))
    let fine = FakeScannerLinkSession()
    fine.recordingText = "second session\n"
    link.upcoming = [jammed, fine]
    let scanner = makeScanner()

    _ = try? await scanner.scan()
    _ = try await scanner.scan()

    let text = try diagnosticsText(of: scanner)
    let second = try XCTUnwrap(text.range(of: "second session"))
    let first = try XCTUnwrap(text.range(of: "first session"))
    XCTAssertLessThan(second.lowerBound, first.lowerBound)
  }

  func testTheDiagnosticsOfAnEarlierLaunchAreOffered() async throws {
    _ = try await makeScanner().scan()

    let relaunched = makeScanner()

    XCTAssertNotNil(relaunched.diagnostics?.file)
    XCTAssertNil(relaunched.diagnostics?.outcome)
  }

  func testAChangedAddressIsRememberedAndUsed() async throws {
    let scanner = makeScanner()

    scanner.changeAddress(" 10.0.0.9 ")
    let relaunched = makeScanner()
    _ = try await relaunched.scan()

    XCTAssertEqual(scanner.address, "10.0.0.9")
    XCTAssertEqual(relaunched.address, "10.0.0.9")
    XCTAssertEqual(link.sessions.first?.address, "10.0.0.9")
  }

  func testAnEmptyAddressGoesBackToFindingTheScanner() {
    let scanner = makeScanner()
    scanner.changeAddress("10.0.0.9")
    XCTAssertEqual(scanner.manualAddress, "10.0.0.9")

    scanner.changeAddress("   ")

    XCTAssertNil(scanner.manualAddress)
    XCTAssertNil(makeScanner().manualAddress)
  }

  func testTheAddressIsFoundAutomaticallyByDefault() {
    XCTAssertNil(makeScanner().manualAddress)
  }

  /// #21 acceptance 1: the scanner on the iPhone's hotspot, the address untouched.
  func testOnTheHotspotTheScannerIsFoundScannedAndRemembered() async throws {
    interfaces = [FakeNetworkInterfaces.hotspot]
    link.answering = ["172.20.10.2"]
    let scanner = makeScanner()

    _ = try await scanner.scan()

    XCTAssertEqual(link.sessions.map(\.address), ["172.20.10.2"])
    XCTAssertEqual(scanner.address, "172.20.10.2")
    XCTAssertEqual(scanner.connection, .connected)
    XCTAssertEqual(scanner.device?.model, "DS-80W")
    XCTAssertNil(scanner.manualAddress)
    XCTAssertEqual(makeScanner().address, "172.20.10.2")
  }

  /// #21 acceptance 2: on the scanner's own DIRECT-… Wi-Fi it scans as in build 12.
  func testOnTheScannersOwnWifiItIsFoundAtItsDirectAddress() async throws {
    interfaces = [FakeNetworkInterfaces.interface("en0", "192.168.223.20", "255.255.255.0")]
    link.answering = ["192.168.223.1"]
    let scanner = makeScanner()

    _ = try await scanner.scan()

    XCTAssertEqual(link.sessions.map(\.address), ["192.168.223.1"])
    XCTAssertEqual(link.probedAddresses, ["192.168.223.1"])
  }

  func testAnAddressIsRememberedOnlyOnceTheScannerOpenedASession() async throws {
    interfaces = [FakeNetworkInterfaces.hotspot]
    link.answering = ["172.20.10.2"]
    let scanner = makeScanner()

    await scanner.checkConnection(.full)

    XCTAssertEqual(scanner.connection, .connected)
    XCTAssertEqual(scanner.address, "172.20.10.2")
    XCTAssertNil(settings.string(forKey: NetworkScanner.rememberedAddressKey))

    let session = FakeScannerLinkSession()
    session.openFailure = .problem(.unreadable, detail: "not an ESC/I-2 scanner")
    link.upcoming = [session]
    _ = try? await scanner.scan()
    XCTAssertNil(settings.string(forKey: NetworkScanner.rememberedAddressKey))

    _ = try await scanner.scan()
    XCTAssertEqual(settings.string(forKey: NetworkScanner.rememberedAddressKey), "172.20.10.2")
  }

  func testWhenNothingAnswersTheScanTriesTheLastAddressAndSaysItIsNotReachable() async throws {
    link.reachable = false
    let session = FakeScannerLinkSession()
    session.openFailure = .problem(.notReachable, detail: "timed out")
    link.upcoming = [session]
    let scanner = makeScanner()

    do {
      _ = try await scanner.scan()
      XCTFail("nothing answers")
    } catch {
      XCTAssertEqual(error as? ScanProblem, .notReachable)
    }
    XCTAssertEqual(session.address, "192.168.223.1")
    XCTAssertEqual(scanner.connection, .notConnected)
  }

  func testAManualAddressIsUsedWithoutSearching() async throws {
    interfaces = [FakeNetworkInterfaces.hotspot]
    let scanner = makeScanner()
    scanner.changeAddress("10.0.0.9")

    await scanner.checkConnection(.full)
    _ = try await scanner.scan()

    XCTAssertEqual(link.probedAddresses, ["10.0.0.9"])
    XCTAssertEqual(link.sessions.map(\.address), ["10.0.0.9"])
  }

  func testAScanAfterASuccessfulCheckDoesNotSearchAgain() async throws {
    let scanner = makeScanner()
    await scanner.checkConnection(.full)
    let probes = link.probedAddresses.count

    _ = try await scanner.scan()

    XCTAssertEqual(link.probedAddresses.count, probes)
  }

  func testCancellingTheSearchCancelsTheScan() async throws {
    interfaces = [FakeNetworkInterfaces.hotspot]
    link.answering = []
    let gate = DispatchSemaphore(value: 0)
    link.probeGate = gate
    let scanner = makeScanner()

    let scan = Task { try await scanner.scan() }
    while !link.events.entries.contains("probe started") {
      try await Task.sleep(for: .milliseconds(5))
    }
    scan.cancel()
    for _ in 0..<50 {
      gate.signal()
    }

    do {
      _ = try await scan.value
      XCTFail("the scan was cancelled")
    } catch {
      XCTAssertTrue(error is CancellationError, "\(error)")
    }
    XCTAssertTrue(link.sessions.isEmpty)
    XCTAssertEqual(scanner.activity, .idle)
  }

  func testCheckingTheConnectionFollowsWhetherTheScannerAnswers() async {
    let scanner = makeScanner()

    link.reachable = false
    await scanner.checkConnection(.full)
    XCTAssertEqual(scanner.connection, .notConnected)

    link.reachable = true
    await scanner.checkConnection(.full)
    XCTAssertEqual(scanner.connection, .connected)
    XCTAssertEqual(link.probedAddresses, ["192.168.223.1", "192.168.223.1"])
  }

  func testAScanWaitsForAConnectionCheckInFlight() async throws {
    let gate = DispatchSemaphore(value: 0)
    link.probeGate = gate
    let scanner = makeScanner()

    let check = Task { await scanner.checkConnection(.full) }
    while !link.events.entries.contains("probe started") {
      try await Task.sleep(for: .milliseconds(5))
    }
    let scan = Task { try await scanner.scan() }
    try await Task.sleep(for: .milliseconds(50))
    XCTAssertFalse(link.events.entries.contains("open"))
    gate.signal()
    _ = try await scan.value
    await check.value

    XCTAssertEqual(link.events.entries, ["probe started", "probe ended", "open"])
  }

  func testNoConnectionCheckRunsDuringAScan() async throws {
    let session = FakeScannerLinkSession()
    session.waitsForCancel = true
    link.upcoming = [session]
    let scanner = makeScanner()
    let scan = Task { try await scanner.scan() }
    while scanner.activity != .waitingForPaper {
      try await Task.sleep(for: .milliseconds(5))
    }
    let probesBeforeTheCheck = link.probedAddresses.count

    await scanner.checkConnection(.full)
    scan.cancel()
    _ = try? await scan.value

    XCTAssertEqual(link.probedAddresses.count, probesBeforeTheCheck)
  }

  func testAScanRightAfterAConnectionCheckLetsTheScannerSettle() async throws {
    let scanner = makeScanner()
    await scanner.checkConnection(.full)

    let started = ContinuousClock.now
    _ = try await scanner.scan()

    XCTAssertGreaterThanOrEqual(ContinuousClock.now - started, .milliseconds(900))
  }
  /// #21 review fixes, acceptance 5: with no scanner, the 5-second checks ask
  /// the known addresses and sweep the phone's networks at most once a minute.
  func testWithNoScannerThePeriodicCheckSweepsAtMostOnceAMinute() async {
    interfaces = [FakeNetworkInterfaces.hotspot]
    link.answering = []
    let scanner = makeScanner()
    let start = clock.now

    await scanner.checkConnection(.full)
    XCTAssertEqual(sweeps(), 1)

    for seconds in [5.0, 10, 30, 55, 59] {
      clock.now = start.addingTimeInterval(seconds)
      await scanner.checkConnection(.periodic)
    }
    XCTAssertEqual(sweeps(), 1)
    XCTAssertEqual(link.probedAddresses.filter { $0 == "192.168.223.1" }.count, 6)
    XCTAssertEqual(scanner.connection, .notConnected)

    clock.now = start.addingTimeInterval(60)
    await scanner.checkConnection(.periodic)
    XCTAssertEqual(sweeps(), 2)

    clock.now = start.addingTimeInterval(65)
    await scanner.checkConnection(.periodic)
    XCTAssertEqual(sweeps(), 2)
  }

  /// Screen appear and Skenovat search everywhere at once, whenever the last sweep was.
  func testAppearingAndSkenovatSweepAtOnce() async throws {
    interfaces = [FakeNetworkInterfaces.hotspot]
    link.answering = []
    let session = FakeScannerLinkSession()
    session.openFailure = .problem(.notReachable, detail: "timed out")
    link.upcoming = [session]
    let scanner = makeScanner()

    await scanner.checkConnection(.full)
    clock.now = clock.now.addingTimeInterval(5)
    await scanner.checkConnection(.full)
    XCTAssertEqual(sweeps(), 2)

    clock.now = clock.now.addingTimeInterval(5)
    _ = try? await scanner.scan()
    XCTAssertEqual(sweeps(), 3)

    clock.now = clock.now.addingTimeInterval(5)
    await scanner.checkConnection(.periodic)
    XCTAssertEqual(sweeps(), 3)
  }

  func testAPeriodicCheckWithAScannerFoundAsksOnlyItsAddress() async {
    interfaces = [FakeNetworkInterfaces.hotspot]
    link.answering = ["172.20.10.2"]
    let scanner = makeScanner()
    await scanner.checkConnection(.full)
    let probes = link.probedAddresses.count

    clock.now = clock.now.addingTimeInterval(5)
    await scanner.checkConnection(.periodic)

    XCTAssertEqual(scanner.connection, .connected)
    XCTAssertEqual(Array(link.probedAddresses.dropFirst(probes)), ["172.20.10.2"])
  }

  /// How many times the hotspot subnet was swept: its first host is asked once per sweep.
  private func sweeps() -> Int {
    link.probedAddresses.filter { $0 == "172.20.10.2" }.count
  }
}

/// A clock a test moves by hand.
private final class TestClock {
  var now: Date

  init(_ now: Date) {
    self.now = now
  }
}
