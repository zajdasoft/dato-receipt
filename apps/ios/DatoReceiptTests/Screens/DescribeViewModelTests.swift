import XCTest
@testable import DatoReceipt

@MainActor
final class DescribeViewModelTests: XCTestCase {
  private func makeViewModel(
    _ request: DescribeRequest = .newReceipt(TestData.scan()),
    fixture: LibraryFixture = LibraryFixture()
  ) -> (DescribeViewModel, RecordingNavigation) {
    let navigation = RecordingNavigation()
    let viewModel = DescribeViewModel(
      request: request,
      library: fixture.library,
      storageChoice: StorageChoiceViewModel(storage: fixture.storage, fileNaming: TestData.fileNaming),
      navigation: navigation
    )
    return (viewModel, navigation)
  }

  func testSaveIsDisabledForEmptyText() {
    let (viewModel, _) = makeViewModel()

    XCTAssertEqual(viewModel.text, "")
    XCTAssertFalse(viewModel.canSave)
  }

  func testSaveIsDisabledForWhitespaceOnly() {
    let (viewModel, _) = makeViewModel()

    for whitespace in [" ", "   ", "\n", " \t \n ", "\u{00A0}"] {
      viewModel.text = whitespace
      XCTAssertFalse(viewModel.canSave, "\(whitespace.unicodeScalars.map(\.value))")
    }
  }

  func testSaveIsEnabledOnceTheTextHoldsSomething() {
    let (viewModel, _) = makeViewModel()

    viewModel.text = "  Lana  "

    XCTAssertTrue(viewModel.canSave)
  }

  func testSavingWithoutTextDoesNothing() async {
    let fixture = LibraryFixture()
    let (viewModel, navigation) = makeViewModel(fixture: fixture)
    viewModel.text = "   "

    await viewModel.save()

    XCTAssertTrue(fixture.library.receipts.isEmpty)
    XCTAssertTrue(navigation.calls.isEmpty)
  }

  func testSavingANewReceiptShowsTheSavedScreenAboveTheList() async throws {
    let fixture = LibraryFixture()
    let (viewModel, navigation) = makeViewModel(fixture: fixture)
    viewModel.text = "Lana a karabiny na zakázku Novák"

    await viewModel.save()

    let saved = try XCTUnwrap(fixture.library.receipts.first)
    XCTAssertEqual(saved.purchaseDescription, "Lana a karabiny na zakázku Novák")
    XCTAssertEqual(navigation.calls, [.startOver(.done(SavedReceipt(receipt: saved, outcome: .stored)))])
  }

  func testAFailedSaveStaysOnTheScreenAndSaysSo() async {
    let fixture = LibraryFixture()
    fixture.pdfComposer.failsToCompose = true
    let (viewModel, navigation) = makeViewModel(fixture: fixture)
    viewModel.text = "Káva"

    await viewModel.save()

    XCTAssertTrue(viewModel.saveFailed)
    XCTAssertTrue(navigation.calls.isEmpty)
    XCTAssertTrue(viewModel.canSave)
  }

  func testACorrectionStartsFromTheSavedDescriptionAndGoesBackToTheDetail() async {
    let receipt = TestData.receipt("Lana")
    let fixture = LibraryFixture(receipts: [receipt])
    let (viewModel, navigation) = makeViewModel(.correction(of: receipt.id), fixture: fixture)

    XCTAssertEqual(viewModel.text, "Lana")
    XCTAssertEqual(viewModel.backTitle.key, "describe.back")
    viewModel.text = "Lana a karabiny"
    await viewModel.save()

    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.purchaseDescription, "Lana a karabiny")
    XCTAssertEqual(navigation.calls, [.goBack])
  }

  /// The first save without a provider asks where receipts go, then saves.
  func testTheFirstSaveAsksWhereToStoreAndThenSaves() async {
    let fixture = LibraryFixture(active: nil)
    let (viewModel, navigation) = makeViewModel(fixture: fixture)
    viewModel.text = "Káva"

    XCTAssertTrue(viewModel.needsStorage)
    await viewModel.save()

    XCTAssertTrue(viewModel.isChoosingStorage)
    XCTAssertTrue(fixture.library.receipts.isEmpty)
    XCTAssertTrue(navigation.calls.isEmpty)

    await viewModel.chooseStorage(fixture.provider.id)

    XCTAssertFalse(viewModel.isChoosingStorage)
    XCTAssertEqual(fixture.library.receipts.count, 1)
    XCTAssertEqual(navigation.calls.count, 1)
  }

  /// Build-13 UAT: the save shows that it is working until it is done.
  func testTheScreenShowsItIsBusyWhileSaving() async {
    let fixture = LibraryFixture()
    fixture.provider.holdsUploads = true
    let (viewModel, navigation) = makeViewModel(fixture: fixture)
    viewModel.text = "Káva"
    XCTAssertFalse(viewModel.isBusy)

    let save = Task { await viewModel.save() }
    for _ in 0..<1_000 where fixture.provider.heldUploads.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(fixture.provider.heldUploads.count, 1, "the upload should be under way")
    XCTAssertTrue(viewModel.isBusy)
    XCTAssertFalse(viewModel.canSave)

    fixture.provider.releaseUploads()
    await save.value

    XCTAssertFalse(viewModel.isBusy)
    XCTAssertEqual(navigation.calls.count, 1)
  }

  func testASignInThatDoesNotWorkOutSavesNothing() async {
    let fixture = LibraryFixture(active: nil)
    fixture.provider.capabilities = [.needsSignIn, .confirmsStorage, .deletes]
    fixture.provider.isReady = false
    fixture.provider.failsToSignIn = true
    let (viewModel, navigation) = makeViewModel(fixture: fixture)
    viewModel.text = "Káva"

    await viewModel.save()
    await viewModel.chooseStorage(fixture.provider.id)

    XCTAssertTrue(viewModel.isChoosingStorage)
    XCTAssertTrue(viewModel.storageChoice.signInProblem)
    XCTAssertTrue(fixture.library.receipts.isEmpty)
    XCTAssertTrue(navigation.calls.isEmpty)
  }

  func testANewReceiptLeadsBackToTheScan() {
    let (viewModel, navigation) = makeViewModel()

    XCTAssertEqual(viewModel.backTitle.key, "describe.backToScan")
    viewModel.back()

    XCTAssertEqual(navigation.calls, [.goBack])
  }
}
