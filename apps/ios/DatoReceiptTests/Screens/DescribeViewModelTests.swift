import XCTest
@testable import DatoReceipt

@MainActor
final class DescribeViewModelTests: XCTestCase {
  private func makeViewModel(
    _ request: DescribeRequest = .newReceipt(TestData.scan()),
    fixture: LibraryFixture = LibraryFixture()
  ) -> (DescribeViewModel, RecordingNavigation) {
    let navigation = RecordingNavigation()
    return (DescribeViewModel(request: request, library: fixture.library, navigation: navigation), navigation)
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

  func testTheFirstSaveAsksForTheFolderAndThenSaves() async {
    let fixture = LibraryFixture()
    fixture.remoteStore.needsFolder = true
    let (viewModel, navigation) = makeViewModel(fixture: fixture)
    viewModel.text = "Káva"

    XCTAssertTrue(viewModel.needsFolder)
    await viewModel.save()

    XCTAssertTrue(viewModel.isChoosingFolder)
    XCTAssertTrue(fixture.library.receipts.isEmpty)
    XCTAssertTrue(navigation.calls.isEmpty)

    let folder = URL(fileURLWithPath: "/OneDrive/Dokumenty", isDirectory: true)
    await viewModel.folderChosen(folder)

    XCTAssertEqual(fixture.remoteStore.chosenFolders, [folder])
    XCTAssertEqual(fixture.library.receipts.count, 1)
    XCTAssertEqual(navigation.calls.count, 1)
  }

  func testAnUnusableFolderSaysSoAndSavesNothing() async {
    let fixture = LibraryFixture()
    fixture.remoteStore.needsFolder = true
    let (viewModel, navigation) = makeViewModel(fixture: fixture)
    viewModel.text = "Káva"

    await viewModel.folderChosen(nil)

    XCTAssertTrue(viewModel.folderFailed)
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
