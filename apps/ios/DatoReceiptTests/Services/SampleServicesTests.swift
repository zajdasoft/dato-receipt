import XCTest
@testable import DatoReceipt

@MainActor
final class SampleServicesTests: XCTestCase {
  func testTheUnitTestHostRunsOnTheSampleServicesSoNoTestTouchesTheNetwork() {
    let process = ProcessInfo.processInfo

    XCTAssertEqual(
      ServiceChoice(arguments: process.arguments, environment: process.environment),
      .sample(offline: false)
    )
  }

  func testTheAppOnAPhoneRunsOnTheRealServices() {
    XCTAssertEqual(ServiceChoice(arguments: ["DatoReceipt"], environment: [:]), .live)
    XCTAssertEqual(
      ServiceChoice(arguments: ["DatoReceipt", LaunchArgument.sampleServices, LaunchArgument.sampleOffline], environment: [:]),
      .sample(offline: true)
    )
  }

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

  func testTheSampleScannerUsesATypedAddressAndAnEmptyFieldMeansAutomatic() {
    let scanner = SampleScanner()

    scanner.changeAddress(" 10.0.0.9 ")

    XCTAssertEqual(scanner.address, "10.0.0.9")
    XCTAssertEqual(scanner.manualAddress, "10.0.0.9")

    scanner.changeAddress("")

    XCTAssertEqual(scanner.address, "192.168.223.1")
    XCTAssertNil(scanner.manualAddress)
    XCTAssertNil(scanner.diagnostics)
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
