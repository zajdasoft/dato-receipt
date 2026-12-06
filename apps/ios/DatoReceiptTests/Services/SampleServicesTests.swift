import XCTest
@testable import DatoReceipt

@MainActor
final class SampleServicesTests: XCTestCase {
  func testTheSampleScannerReturnsAPageOnceFedPaper() async throws {
    let scanner = SampleScanner(now: { TestData.saturdayEvening })
    let scan = Task { try await scanner.scan() }
    await Task.yield()

    scanner.feedSamplePaper()
    let page = try await scan.value

    XCTAssertEqual(page.source, .scanner)
    XCTAssertEqual(page.capturedAt, TestData.saturdayEvening)
    XCTAssertEqual(page.lengthInCentimetres, 33)
  }

  func testCancellingAWaitingSampleScanEndsIt() async {
    let scanner = SampleScanner()
    let scan = Task { try await scanner.scan() }
    await Task.yield()

    scan.cancel()

    do {
      _ = try await scan.value
      XCTFail("the scan should have been cancelled")
    } catch {
      XCTAssertTrue(error is CancellationError)
    }
  }

  func testTheOfflineSampleRemoteStoreLetsUploadsWait() async throws {
    let file = RemoteFile(folder: ["Účtenky"], name: "a.pdf")

    let online = try await SampleRemoteStore(connectivity: .online).upload(Data(), to: file)
    let offline = try await SampleRemoteStore(connectivity: .offline).upload(Data(), to: file)

    XCTAssertEqual(online, .stored)
    XCTAssertEqual(offline, .pending)
  }

  func testTheComingSoonScannerNeverScans() async {
    let scanner = ComingSoonScanner()

    XCTAssertEqual(scanner.connection, .notYetSupported)
    do {
      _ = try await scanner.scan()
      XCTFail("the scanner is not supported yet")
    } catch {
      XCTAssertNotNil(error as? ScannerError)
    }
  }

  func testTheSampleHistoryIsTheDesignsThreeReceiptsNewestFirst() {
    let receipts = SampleReceipts.make(now: TestData.saturdayEvening, fileNaming: TestData.fileNaming)
    let store = SampleReceiptStore(receipts: receipts.reversed())

    XCTAssertEqual(
      store.receipts.map(\.purchaseDescription),
      ["Lana a karabiny na zakázku Novák", "Tankování, cesta do Brna", "Kancelářské potřeby"]
    )
    XCTAssertEqual(store.receipts.map(\.uploadState), [.uploading, .uploaded, .waitingForUpload])
  }
}
