import XCTest
@testable import DatoReceipt

@MainActor
final class DetailViewModelTests: XCTestCase {
  private let receipt = TestData.receipt()

  private func makeViewModel(fixture: LibraryFixture) -> (DetailViewModel, RecordingNavigation) {
    let navigation = RecordingNavigation()
    let viewModel = DetailViewModel(
      receiptId: receipt.id,
      library: fixture.library,
      storageChoice: StorageChoiceViewModel(storage: fixture.storage, fileNaming: TestData.fileNaming),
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
    XCTAssertEqual(fixture.store.pendingRemoteDeletes, [receipt.remoteFile])
    XCTAssertFalse(viewModel.isConfirmingDelete)
    XCTAssertEqual(navigation.calls, [.goBack])

    await fixture.library.refreshUploads()
    XCTAssertEqual(fixture.provider.deletedFiles, [receipt.remoteFile])
  }

  /// Round 2: Odstranit goes back as soon as the receipt is off the phone; a
  /// remote delete still in flight on weak signal does not hold Detail up.
  func testOdstranitGoesBackWhileARemoteDeleteIsInFlight() async throws {
    let earlier = TestData.receipt("Káva")
    let fixture = LibraryFixture(receipts: [earlier, receipt])
    fixture.provider.failsToDelete = true
    try await fixture.library.delete(id: earlier.id)
    fixture.provider.failsToDelete = false
    fixture.provider.holdsDeletes = true
    let poller = Task { await fixture.library.refreshUploads() }
    for _ in 0..<1_000 where fixture.provider.heldDeletes.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(fixture.provider.heldDeletes.count, 1, "the earlier remote delete should be in flight")
    let (viewModel, navigation) = makeViewModel(fixture: fixture)

    viewModel.requestDelete()
    let confirming = Task { await viewModel.confirmDelete() }
    for _ in 0..<1_000 where navigation.calls.isEmpty {
      await Task.yield()
    }

    XCTAssertEqual(navigation.calls, [.goBack], "Detail should not wait for the storage")
    XCTAssertTrue(fixture.library.receipts.isEmpty)
    XCTAssertEqual(Set(fixture.store.pendingRemoteDeletes), [earlier.remoteFile, receipt.remoteFile])
    fixture.provider.releaseDeletes()
    await poller.value
    await confirming.value
    await fixture.library.refreshUploads()
    XCTAssertTrue(fixture.store.pendingRemoteDeletes.isEmpty)
  }

  /// The phone itself could not delete. (A storage that cannot delete now no
  /// longer stops Odstranit: acceptance 10, 2026-12-12.)
  func testAFailedDeleteStaysAndSaysSo() async {
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.store.failsToDelete = true
    let (viewModel, navigation) = makeViewModel(fixture: fixture)

    viewModel.requestDelete()
    await viewModel.confirmDelete()

    XCTAssertTrue(viewModel.deleteFailed)
    XCTAssertTrue(navigation.calls.isEmpty)
    XCTAssertEqual(fixture.library.receipts, [receipt])
  }

  /// Acceptance 10: offline, Odstranit still takes the receipt off the phone.
  func testOfflineConfirmingStillRemovesTheReceiptFromThePhone() async {
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.failsToDelete = true
    let (viewModel, navigation) = makeViewModel(fixture: fixture)

    viewModel.requestDelete()
    await viewModel.confirmDelete()

    XCTAssertFalse(viewModel.deleteFailed)
    XCTAssertEqual(fixture.store.deletedIds, [receipt.id])
    XCTAssertEqual(fixture.store.pendingRemoteDeletes, [receipt.remoteFile])
    XCTAssertEqual(navigation.calls, [.goBack])
  }

  /// Acceptance 13: the prompt names the receipt's own storage.
  func testTheDeletePromptNamesTheReceiptsOwnStorage() {
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.name = LocalizedStringResource("storage.onThisPhone.name")
    let (viewModel, _) = makeViewModel(fixture: fixture)

    XCTAssertEqual(viewModel.deleteMessage.key, "detail.delete.message %@")
    let text = String(localized: viewModel.deleteMessage)
    XCTAssertFalse(text.contains("OneDrive"), text)
    XCTAssertTrue(text.contains("iPhon"), text)
  }

  /// Acceptance 13: a receipt whose storage cannot delete, or that has none here, is removed from the phone only.
  func testTheDeletePromptSaysPhoneOnlyWhenTheStorageKeepsTheFile() {
    let cannotDelete = LibraryFixture(receipts: [receipt])
    cannotDelete.provider.capabilities = [.confirmsStorage]
    XCTAssertEqual(makeViewModel(fixture: cannotDelete).0.deleteMessage.key, "detail.delete.phoneOnly")

    var older = receipt
    older.remoteFile.providerId = nil
    let beforeProviders = LibraryFixture(receipts: [older])
    XCTAssertEqual(makeViewModel(fixture: beforeProviders).0.deleteMessage.key, "detail.delete.phoneOnly")
  }

  /// Acceptance 12: a receipt waiting because its storage is signed out says so and offers Přihlásit.
  func testASignedOutReceiptOffersSignIn() async {
    var waiting = receipt
    waiting.uploadState = .waitingForUpload
    let fixture = LibraryFixture(receipts: [waiting])
    fixture.provider.capabilities = [.needsSignIn, .confirmsStorage, .deletes]
    fixture.provider.isReady = false
    let (viewModel, _) = makeViewModel(fixture: fixture)

    XCTAssertTrue(viewModel.waitsForSignIn)
    await viewModel.signIn()

    XCTAssertEqual(fixture.provider.signIns, 1)
    XCTAssertFalse(viewModel.waitsForSignIn)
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
}
