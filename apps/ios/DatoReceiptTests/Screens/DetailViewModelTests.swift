import XCTest
@testable import DatoReceipt

@MainActor
final class DetailViewModelTests: XCTestCase {
  private let receipt = TestData.receipt()

  private func makeViewModel(
    fixture: LibraryFixture,
    scanner: FakeScanner = FakeScanner(),
    camera: FakeCamera = FakeCamera()
  ) -> (DetailViewModel, RecordingNavigation) {
    let navigation = RecordingNavigation()
    let viewModel = DetailViewModel(
      receiptId: receipt.id,
      library: fixture.library,
      scanner: scanner,
      camera: camera,
      navigation: navigation,
      dateFormatter: ReceiptDateFormatter(timeZone: TestData.timeZone, now: { TestData.saturdayEvening })
    )
    return (viewModel, navigation)
  }

  /// #21: the detail shows where the PDF really is.
  func testTheDetailShowsTheReceiptsFolder() {
    let fixture = LibraryFixture(receipts: [receipt])
    let (viewModel, _) = makeViewModel(fixture: fixture)

    XCTAssertEqual(viewModel.location?.key, "remote.folder %@")
  }

  func testOdstranitAsksBeforeDeletingAnything() {
    let fixture = LibraryFixture(receipts: [receipt])
    let (viewModel, navigation) = makeViewModel(fixture: fixture)

    viewModel.requestDelete()

    XCTAssertTrue(viewModel.isConfirmingDelete)
    XCTAssertTrue(fixture.store.deletedIds.isEmpty)
    XCTAssertTrue(fixture.provider.deletedFiles.isEmpty)
    XCTAssertTrue(navigation.calls.isEmpty)
  }

  func testCancellingTheConfirmationKeepsTheReceipt() {
    let fixture = LibraryFixture(receipts: [receipt])
    let (viewModel, _) = makeViewModel(fixture: fixture)

    viewModel.requestDelete()
    viewModel.cancelDelete()

    XCTAssertFalse(viewModel.isConfirmingDelete)
    XCTAssertTrue(fixture.store.deletedIds.isEmpty)
    XCTAssertTrue(fixture.provider.deletedFiles.isEmpty)
    XCTAssertEqual(fixture.library.receipts, [receipt])
  }

  func testConfirmingDeletesOnThePhoneAndInTheStorage() async {
    let fixture = LibraryFixture(receipts: [receipt])
    let (viewModel, navigation) = makeViewModel(fixture: fixture)

    viewModel.requestDelete()
    await viewModel.confirmDelete()

    XCTAssertEqual(fixture.store.deletedIds, [receipt.id])
    XCTAssertEqual(fixture.provider.deletedFiles, [receipt.remoteFile])
    XCTAssertFalse(viewModel.isConfirmingDelete)
    XCTAssertEqual(navigation.calls, [.goBack])
  }

  func testAFailedDeleteStaysAndSaysSo() async {
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.failsToDelete = true
    let (viewModel, navigation) = makeViewModel(fixture: fixture)

    viewModel.requestDelete()
    await viewModel.confirmDelete()

    XCTAssertTrue(viewModel.deleteFailed)
    XCTAssertTrue(navigation.calls.isEmpty)
    XCTAssertEqual(fixture.library.receipts, [receipt])
  }

  func testTheDetailShowsTheReceipt() {
    let (viewModel, _) = makeViewModel(fixture: LibraryFixture(receipts: [receipt]))

    XCTAssertEqual(viewModel.title, "Lana a karabiny na zakázku Novák")
    XCTAssertTrue(viewModel.date.hasSuffix("18:21"))
    XCTAssertEqual(viewModel.uploadState, .uploaded)
  }

  func testTheMenuActionsOpenTheirScreens() async {
    let (viewModel, navigation) = makeViewModel(fixture: LibraryFixture(receipts: [receipt]))

    XCTAssertEqual(viewModel.recaptureTitle.key, "detail.rescan")
    await viewModel.recapture()
    viewModel.editDescription()

    XCTAssertEqual(
      navigation.calls,
      [.show(.scan(.replacement(of: receipt.id))), .show(.describe(.correction(of: receipt.id)))]
    )
  }

  func testWithoutAScannerTheReceiptIsPhotographedAgain() async {
    let scanner = FakeScanner()
    scanner.connection = .notYetSupported
    let camera = FakeCamera()
    let photo = TestData.photo()
    camera.result = .success(photo)
    let (viewModel, navigation) = makeViewModel(fixture: LibraryFixture(receipts: [receipt]), scanner: scanner, camera: camera)

    XCTAssertEqual(viewModel.recaptureTitle.key, "detail.retakePhoto")
    await viewModel.recapture()

    XCTAssertEqual(navigation.calls, [.show(.review(photo, .replacement(of: receipt.id)))])
  }
}
