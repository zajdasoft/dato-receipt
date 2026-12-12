import XCTest
@testable import DatoReceipt

@MainActor
final class ReceiptsViewModelTests: XCTestCase {
  private struct Subject {
    let viewModel: ReceiptsViewModel
    let scanner: FakeScanner
    let camera: FakeCamera
    let navigation: RecordingNavigation
  }

  private func makeSubject(receipts: [Receipt] = []) -> Subject {
    let scanner = FakeScanner()
    let camera = FakeCamera()
    let navigation = RecordingNavigation()
    let viewModel = ReceiptsViewModel(
      library: LibraryFixture(receipts: receipts).library,
      scanner: scanner,
      camera: camera,
      navigation: navigation,
      dateFormatter: ReceiptDateFormatter(timeZone: TestData.timeZone, now: { TestData.saturdayEvening })
    )
    return Subject(viewModel: viewModel, scanner: scanner, camera: camera, navigation: navigation)
  }

  func testRowsShowDescriptionDateAndState() {
    let receipt = TestData.receipt("Kancelářské potřeby", createdAt: TestData.date(2026, 12, 1, 17, 2), uploadState: .waitingForUpload)

    let rows = makeSubject(receipts: [receipt]).viewModel.rows

    XCTAssertEqual(
      rows,
      [ReceiptsViewModel.Row(id: receipt.id, title: "Kancelářské potřeby", date: "1. 12. 17:02", uploadState: .waitingForUpload)]
    )
  }

  /// Build-13 UAT: a row waiting because its storage is signed out is told apart from one waiting for signal.
  func testARowWaitingForSignInIsToldApart() {
    let receipt = TestData.receipt("Káva", uploadState: .waitingForUpload)
    let fixture = LibraryFixture(receipts: [receipt])
    let viewModel = ReceiptsViewModel(
      library: fixture.library,
      scanner: FakeScanner(),
      camera: FakeCamera(),
      navigation: RecordingNavigation(),
      dateFormatter: ReceiptDateFormatter(timeZone: TestData.timeZone, now: { TestData.saturdayEvening })
    )
    XCTAssertEqual(viewModel.rows.map(\.waitsForSignIn), [false])

    fixture.provider.capabilities = [.needsSignIn, .confirmsStorage, .deletes]
    fixture.provider.isReady = false

    XCTAssertEqual(viewModel.rows.map(\.waitsForSignIn), [true])
  }

  func testTheScanButtonCarriesTheScannerState() {
    let subject = makeSubject()

    XCTAssertEqual(subject.viewModel.scannerState.key, "receipts.scanner.connected %@")
    subject.scanner.connection = .searching
    XCTAssertEqual(subject.viewModel.scannerState.key, "receipts.scanner.searching")
    subject.scanner.connection = .notConnected
    XCTAssertEqual(subject.viewModel.scannerState.key, "receipts.scanner.notConnected")
  }

  func testTheListAsksWhetherTheScannerAnswers() async throws {
    let subject = makeSubject()

    let refresh = Task { await subject.viewModel.keepScannerStatusFresh() }
    while subject.scanner.connectionChecks == 0 {
      try await Task.sleep(for: .milliseconds(5))
    }
    refresh.cancel()

    XCTAssertGreaterThanOrEqual(subject.scanner.connectionChecks, 1)
    XCTAssertEqual(subject.scanner.searches.first, .full)
    XCTAssertTrue(subject.scanner.searches.dropFirst().allSatisfy { $0 == .periodic })
  }

  func testScanningOpensTheScanScreen() {
    let subject = makeSubject()

    subject.viewModel.scan()

    XCTAssertEqual(subject.navigation.calls, [.show(.scan(.newReceipt))])
  }

  func testAPhotoGoesStraightToTheLegibilityCheck() async {
    let subject = makeSubject()
    let photo = TestData.photo()
    subject.camera.result = .success(photo)

    await subject.viewModel.takePhoto()

    XCTAssertEqual(subject.navigation.calls, [.show(.review(photo, .newReceipt))])
  }

  func testACancelledPhotoGoesNowhere() async {
    let subject = makeSubject()
    subject.camera.result = .success(nil)

    await subject.viewModel.takePhoto()

    XCTAssertTrue(subject.navigation.calls.isEmpty)
    XCTAssertFalse(subject.viewModel.photoFailed)
  }

  func testAFailedPhotoIsReported() async {
    let subject = makeSubject()
    subject.camera.result = .failure(FakeFailure.unavailable)

    await subject.viewModel.takePhoto()

    XCTAssertTrue(subject.viewModel.photoFailed)
    XCTAssertTrue(subject.navigation.calls.isEmpty)
  }

  func testARowOpensItsDetailAndTheGearOpensSettings() {
    let subject = makeSubject()
    let id = UUID()

    subject.viewModel.openReceipt(id: id)
    subject.viewModel.openSettings()

    XCTAssertEqual(subject.navigation.calls, [.show(.detail(id)), .show(.settings)])
  }
}
