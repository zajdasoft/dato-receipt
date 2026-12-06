import XCTest
@testable import DatoReceipt

@MainActor
final class NetworkScannerTests: XCTestCase {
  private let folder = FileManager.default.temporaryDirectory
    .appendingPathComponent("NetworkScannerTests-\(UUID().uuidString)", isDirectory: true)
  private let settings = UserDefaults(suiteName: "NetworkScannerTests-\(UUID().uuidString)") ?? .standard
  private let link = FakeScannerLink()

  private func makeScanner() -> NetworkScanner {
    NetworkScanner(
      link: link,
      settings: settings,
      diagnosticsFolder: folder.appendingPathComponent("Diagnostics", isDirectory: true),
      capturesFolder: folder.appendingPathComponent("Captures", isDirectory: true),
      appVersion: "0.3.0",
      now: { TestData.saturdayEvening }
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

  func testAnEmptyAddressIsIgnored() {
    let scanner = makeScanner()

    scanner.changeAddress("   ")

    XCTAssertEqual(scanner.address, "192.168.223.1")
  }

  func testCheckingTheConnectionFollowsWhetherTheScannerAnswers() async {
    let scanner = makeScanner()

    link.reachable = false
    await scanner.checkConnection()
    XCTAssertEqual(scanner.connection, .notConnected)

    link.reachable = true
    await scanner.checkConnection()
    XCTAssertEqual(scanner.connection, .connected)
    XCTAssertEqual(link.probedAddresses, ["192.168.223.1", "192.168.223.1"])
  }

  func testAScanWaitsForAConnectionCheckInFlight() async throws {
    let gate = DispatchSemaphore(value: 0)
    link.probeGate = gate
    let scanner = makeScanner()

    let check = Task { await scanner.checkConnection() }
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

    await scanner.checkConnection()
    scan.cancel()
    _ = try? await scan.value

    XCTAssertTrue(link.probedAddresses.isEmpty)
  }

  func testAScanRightAfterAConnectionCheckLetsTheScannerSettle() async throws {
    let scanner = makeScanner()
    await scanner.checkConnection()

    let started = ContinuousClock.now
    _ = try await scanner.scan()

    XCTAssertGreaterThanOrEqual(ContinuousClock.now - started, .milliseconds(900))
  }
}
