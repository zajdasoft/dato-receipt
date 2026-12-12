import XCTest
@testable import DatoReceipt

@MainActor
final class ReceiptLibraryTests: XCTestCase {
  func testAddingStoresOnThePhoneAndUploadsThePDF() async throws {
    let fixture = LibraryFixture()

    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "  Lana a karabiny  ")

    XCTAssertEqual(saved.outcome, .stored)
    XCTAssertEqual(saved.receipt.purchaseDescription, "Lana a karabiny")
    XCTAssertEqual(saved.receipt.uploadState, .uploaded)
    XCTAssertEqual(fixture.pdfComposer.composedDescriptions, ["Lana a karabiny"])
    XCTAssertNotNil(fixture.library.pdfFile(of: saved.receipt.id))
    XCTAssertEqual(
      fixture.provider.uploadedFiles,
      [RemoteFile(folder: ["Účtenky", "2026", "12"], name: "2026-12-05_18-21_Lana_a_karabiny.pdf", providerId: TestData.providerId)]
    )
    XCTAssertEqual(fixture.store.savedReceipts.map(\.uploadState), [.uploading, .uploaded])
    XCTAssertEqual(fixture.library.receipts, [saved.receipt])
  }

  func testWithoutAConnectionTheReceiptWaitsForUpload() async throws {
    let fixture = LibraryFixture()
    fixture.provider.uploadOutcome = .pending

    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(saved.outcome, .pending)
    XCTAssertEqual(saved.receipt.uploadState, .waitingForUpload)
    XCTAssertEqual(fixture.library.receipts.first?.uploadState, .waitingForUpload)
  }

  func testAFailedUploadKeepsTheReceiptOnThePhoneWaiting() async throws {
    let fixture = LibraryFixture()
    fixture.provider.failsToUpload = true

    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(saved.outcome, .pending)
    XCTAssertEqual(fixture.library.receipts.first?.uploadState, .waitingForUpload)
  }

  func testAProviderThatCannotTellGivesUnconfirmed() async throws {
    let fixture = LibraryFixture()
    fixture.provider.uploadOutcome = .unconfirmed

    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(saved.outcome, .unconfirmed)
    XCTAssertEqual(saved.receipt.uploadState, .unconfirmed)
  }

  func testTheSameDescriptionInTheSameMinuteGetsAUniqueName() async throws {
    let fixture = LibraryFixture()

    let first = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
    let second = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(first.receipt.remoteFile.name, "2026-12-05_18-21_Kava.pdf")
    XCTAssertEqual(second.receipt.remoteFile.name, "2026-12-05_18-21_Kava_2.pdf")
  }

  func testDeletingRemovesTheReceiptFromThePhoneAndTheStorage() async throws {
    let receipt = TestData.receipt()
    let fixture = LibraryFixture(receipts: [receipt])

    try await fixture.library.delete(id: receipt.id)

    XCTAssertEqual(fixture.store.deletedIds, [receipt.id])
    XCTAssertTrue(fixture.library.receipts.isEmpty)
    XCTAssertTrue(fixture.provider.deletedFiles.isEmpty, "the storage is not waited for")
    XCTAssertEqual(fixture.store.pendingRemoteDeletes, [receipt.remoteFile])

    await fixture.library.refreshUploads()

    XCTAssertEqual(fixture.provider.deletedFiles, [receipt.remoteFile])
    XCTAssertTrue(fixture.store.pendingRemoteDeletes.isEmpty)
  }

  /// Round 2: a refresh in flight while the description is corrected does not
  /// save its older copy of the receipt over the correction.
  func testARefreshInFlightDoesNotUndoACorrection() async throws {
    let receipt = TestData.receipt("Lana", uploadState: .waitingForUpload)
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.statuses[receipt.remoteFile] = .stored
    fixture.provider.holdsStatusRequests = true
    let refresh = Task { await fixture.library.refreshUploads() }
    for _ in 0..<1_000 where fixture.provider.heldStatusRequests.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(fixture.provider.heldStatusRequests.count, 1, "the refresh should be in flight")

    let corrected = try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny")
    fixture.provider.releaseStatusRequests()
    await refresh.value

    let current = try XCTUnwrap(fixture.library.receipt(id: receipt.id))
    XCTAssertEqual(current.purchaseDescription, "Lana a karabiny")
    XCTAssertEqual(current.remoteFile, corrected.receipt.remoteFile)
    XCTAssertEqual(current.uploadState, .uploaded)
  }

  /// Round 2 / R1: a refresh in flight while the scan is replaced under the
  /// same name does not clear the flag and report the old file as stored.
  func testARefreshInFlightDoesNotUndoAReplacedScan() async throws {
    let receipt = TestData.receipt("Káva", uploadState: .waitingForUpload)
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.statuses[receipt.remoteFile] = .stored
    fixture.provider.holdsStatusRequests = true
    let refresh = Task { await fixture.library.refreshUploads() }
    for _ in 0..<1_000 where fixture.provider.heldStatusRequests.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(fixture.provider.heldStatusRequests.count, 1, "the refresh should be in flight")

    fixture.provider.failsToUpload = true
    let newPage = TestData.scan(at: TestData.date(2026, 12, 6, 9, 0))
    _ = try await fixture.library.replaceScan(of: receipt.id, with: newPage, purchaseDescription: "Káva")
    fixture.provider.releaseStatusRequests()
    await refresh.value

    let current = try XCTUnwrap(fixture.library.receipt(id: receipt.id))
    XCTAssertEqual(current.page, newPage)
    XCTAssertEqual(current.remoteMayHoldOlderVersion, true)
    XCTAssertEqual(current.uploadState, .waitingForUpload)
  }

  /// Round 2: a refresh in flight while the receipt is deleted does not bring it back.
  func testARefreshInFlightDoesNotBringADeletedReceiptBack() async throws {
    let receipt = TestData.receipt(uploadState: .waitingForUpload)
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.statuses[receipt.remoteFile] = .stored
    fixture.provider.holdsStatusRequests = true
    let refresh = Task { await fixture.library.refreshUploads() }
    for _ in 0..<1_000 where fixture.provider.heldStatusRequests.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(fixture.provider.heldStatusRequests.count, 1, "the refresh should be in flight")

    try await fixture.library.delete(id: receipt.id)
    fixture.provider.releaseStatusRequests()
    await refresh.value

    XCTAssertNil(fixture.library.receipt(id: receipt.id))
    XCTAssertTrue(fixture.library.receipts.isEmpty)
    let refreshed = await fixture.library.refreshUpload(of: receipt.id)
    XCTAssertNil(refreshed)
  }

  /// Round 3 / R1: a correction renaming the receipt back to an earlier name
  /// while a refresh deletes that earlier file keeps its own upload, and the
  /// record is stored only on that upload's confirmation.
  func testACorrectionRenamingBackWhileARefreshDeletesTheEarlierFileKeepsTheNewUpload() async throws {
    let receipt = TestData.receipt("Lana")
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.failsToDelete = true
    let renamed = try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny")
    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.supersededRemoteFiles, [receipt.remoteFile])
    fixture.provider.failsToDelete = false
    fixture.provider.statuses[renamed.receipt.remoteFile] = .stored
    fixture.provider.holdsStatusRequests = true
    let refresh = Task { await fixture.library.refreshUploads() }
    for _ in 0..<1_000 where fixture.provider.heldStatusRequests.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(fixture.provider.heldStatusRequests.count, 1, "the refresh should be in flight")

    let back = try await fixture.library.updateDescription(of: receipt.id, to: "Lana")
    fixture.provider.releaseStatusRequests()
    await refresh.value
    await fixture.library.refreshUploads()

    let current = try XCTUnwrap(fixture.library.receipt(id: receipt.id))
    XCTAssertEqual(current.remoteFile, back.receipt.remoteFile)
    XCTAssertEqual(current.remoteFile.name, "2026-12-05_18-21_Lana_2.pdf", "an earlier name still to be deleted stays taken")
    let calls = fixture.provider.calls
    let ownUpload = try XCTUnwrap(calls.lastIndex(of: .upload(current.remoteFile)), "\(calls)")
    XCTAssertFalse(
      calls[ownUpload...].contains { call in
        if case .delete(let file) = call {
          return file.isSameLocation(as: current.remoteFile)
        }
        return false
      },
      "the receipt's current file was deleted after its upload: \(calls)"
    )
    XCTAssertEqual(current.uploadState, .uploaded)
  }

  /// Round 3 / R1: a refresh whose receipt changed while it asked the storage
  /// does nothing more with its older copy; the next refresh asks about the new one.
  func testARefreshDoesNotDeleteAFileThatIsNowTheReceiptsCurrentOne() async throws {
    let receipt = TestData.receipt("Lana")
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.failsToDelete = true
    let renamed = try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny")
    fixture.provider.failsToDelete = false
    fixture.provider.statuses[renamed.receipt.remoteFile] = .stored
    fixture.provider.holdsStatusRequests = true
    let refresh = Task { await fixture.library.refreshUploads() }
    for _ in 0..<1_000 where fixture.provider.heldStatusRequests.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(fixture.provider.heldStatusRequests.count, 1, "the refresh should be in flight")

    var current = try XCTUnwrap(fixture.library.receipt(id: receipt.id))
    current.supersededRemoteFiles = [current.remoteFile]
    current.remoteFile = receipt.remoteFile
    try await fixture.store.save(current)
    fixture.provider.releaseStatusRequests()
    await refresh.value

    XCTAssertFalse(fixture.provider.deletedFiles.contains { $0.isSameLocation(as: receipt.remoteFile) }, "\(fixture.provider.calls)")
  }

  /// Round 3: Odstranit while a correction's upload is in flight. The upload's
  /// final save does not bring the receipt back, and the file it just
  /// uploaded is queued for delete again (the queued delete may have run
  /// before the upload landed).
  func testAReceiptDeletedWhileItsUploadIsInFlightStaysDeletedAndTheUploadedFileIsQueued() async throws {
    let receipt = TestData.receipt("Lana")
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.uploadReference = "item-9"
    fixture.provider.holdsUploads = true
    let correction = Task { try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny") }
    for _ in 0..<1_000 where fixture.provider.heldUploads.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(fixture.provider.heldUploads.count, 1, "the upload should be in flight")
    let uploading = try XCTUnwrap(fixture.library.receipt(id: receipt.id)).remoteFile

    try await fixture.library.delete(id: receipt.id)
    await fixture.library.refreshUploads()
    fixture.provider.releaseUploads()
    _ = try? await correction.value

    XCTAssertNil(fixture.library.receipt(id: receipt.id))
    XCTAssertTrue(fixture.library.receipts.isEmpty)
    let queued = try XCTUnwrap(fixture.store.pendingRemoteDeletes.first { $0.isSameLocation(as: uploading) })
    XCTAssertEqual(queued.reference, "item-9")

    await fixture.library.refreshUploads()

    XCTAssertEqual(fixture.provider.calls.last { call in
      switch call {
      case .upload(let file), .delete(let file):
        file.isSameLocation(as: uploading)
      }
    }, .delete(queued))
    XCTAssertNil(fixture.library.receipt(id: receipt.id))
  }

  /// Was "when the storage cannot delete, the phone keeps the receipt"; acceptance 10
  /// (2026-12-12) reverses that, so the subject is now a phone that cannot delete.
  func testWhenThePhoneCannotDeleteTheReceiptStaysAndNothingIsQueued() async {
    let receipt = TestData.receipt()
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.store.failsToDelete = true

    do {
      try await fixture.library.delete(id: receipt.id)
      XCTFail("delete should have thrown")
    } catch {
      XCTAssertEqual(fixture.library.receipts, [receipt])
      XCTAssertTrue(fixture.provider.deletedFiles.isEmpty)
      XCTAssertTrue(fixture.store.pendingRemoteDeletes.isEmpty)
    }
  }

  /// Acceptance 10: offline or signed out, Odstranit removes the receipt from the
  /// phone at once; the remote delete waits and runs once the provider can.
  func testOfflineDeletingRemovesTheReceiptAtOnceAndTheRemoteFileLater() async throws {
    let receipt = TestData.receipt()
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.failsToDelete = true

    try await fixture.library.delete(id: receipt.id)

    XCTAssertEqual(fixture.store.deletedIds, [receipt.id])
    XCTAssertTrue(fixture.library.receipts.isEmpty)
    XCTAssertEqual(fixture.store.pendingRemoteDeletes, [receipt.remoteFile])

    await fixture.library.refreshUploads()
    XCTAssertEqual(fixture.store.pendingRemoteDeletes, [receipt.remoteFile], "still offline: the delete waits")

    fixture.provider.failsToDelete = false
    await fixture.library.refreshUploads()

    XCTAssertEqual(fixture.provider.deletedFiles, [receipt.remoteFile])
    XCTAssertTrue(fixture.store.pendingRemoteDeletes.isEmpty)
  }

  /// The queue lives in the store, so a library started afresh (the app restarted) still runs it.
  func testAQueuedRemoteDeleteRunsAfterARestart() async throws {
    let receipt = TestData.receipt()
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.failsToDelete = true
    try await fixture.library.delete(id: receipt.id)

    fixture.provider.failsToDelete = false
    let restarted = ReceiptLibrary(
      store: fixture.store,
      pdfComposer: fixture.pdfComposer,
      storage: fixture.storage,
      fileNaming: TestData.fileNaming
    )
    await restarted.refreshUploads()

    XCTAssertEqual(fixture.provider.deletedFiles, [receipt.remoteFile])
    XCTAssertTrue(fixture.store.pendingRemoteDeletes.isEmpty)
  }

  /// A name still waiting for its remote delete is taken: a new receipt never
  /// gets a path the queued delete would later remove.
  func testANameWaitingForItsRemoteDeleteIsNotGivenToANewReceipt() async throws {
    let fixture = LibraryFixture()
    let first = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
    fixture.provider.failsToDelete = true
    try await fixture.library.delete(id: first.receipt.id)

    let second = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(first.receipt.remoteFile.name, "2026-12-05_18-21_Kava.pdf")
    XCTAssertEqual(second.receipt.remoteFile.name, "2026-12-05_18-21_Kava_2.pdf")
  }

  /// Acceptance 8 / R1: a new scan under the same name whose upload failed is
  /// not stored just because the provider still has the previous file there.
  func testAReplacedScanWhoseUploadFailedIsNotStoredOnTheStrengthOfTheOldFile() async throws {
    let receipt = TestData.receipt("Káva")
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.statuses[receipt.remoteFile] = .stored
    fixture.provider.failsToUpload = true

    let saved = try await fixture.library.replaceScan(of: receipt.id, with: TestData.scan(), purchaseDescription: "Káva")
    XCTAssertEqual(saved.receipt.remoteFile.name, receipt.remoteFile.name)
    XCTAssertEqual(saved.outcome, .pending)

    await fixture.library.refreshUploads()
    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.uploadState, .waitingForUpload)
    _ = await fixture.library.refreshUpload(of: receipt.id)
    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.uploadState, .waitingForUpload)

    fixture.provider.failsToUpload = false
    await fixture.library.refreshUploads()

    XCTAssertEqual(fixture.provider.uploadedFiles, [receipt.remoteFile])
    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.uploadState, .uploaded)
  }

  /// Acceptance 8 / R1: a correction whose file name stays ("Káva" → "Kava").
  func testACorrectionKeepingTheNameIsNotStoredOnTheStrengthOfTheOldFile() async throws {
    let receipt = TestData.receipt("Káva")
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.statuses[receipt.remoteFile] = .stored
    fixture.provider.uploadOutcome = .pending

    let saved = try await fixture.library.updateDescription(of: receipt.id, to: "Kava")
    XCTAssertEqual(saved.receipt.remoteFile.name, receipt.remoteFile.name)
    XCTAssertEqual(saved.outcome, .pending)

    await fixture.library.refreshUploads()

    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.uploadState, .waitingForUpload)
    XCTAssertEqual(fixture.provider.uploadedFiles.count, 2, "asked by uploading again, not by the old file's status")
  }

  /// Corrections of receipts from before storage providers: the old file has no
  /// provider to delete it, so it is let go instead of being asked about forever.
  func testACorrectedReceiptFromBeforeProvidersIsNotCheckedForever() async throws {
    var receipt = TestData.receipt("Lana")
    receipt.remoteFile.providerId = nil
    let fixture = LibraryFixture(receipts: [receipt])

    let saved = try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny")
    XCTAssertEqual(saved.receipt.uploadState, .uploaded)
    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.supersededRemoteFiles, [])

    await fixture.library.refreshUploads()
    await fixture.library.refreshUploads()

    XCTAssertEqual(fixture.provider.statusRequests, 0)
    XCTAssertTrue(fixture.provider.deletedFiles.isEmpty)
  }

  /// Build-13 UAT: offline and signed out are two different waits.
  func testAReceiptWaitsForSignInOnlyWhileItsProviderIsSignedOut() async throws {
    let fixture = LibraryFixture()
    fixture.provider.capabilities = [.needsSignIn, .confirmsStorage, .deletes]
    fixture.provider.failsToUpload = true
    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
    let waiting = try XCTUnwrap(fixture.library.receipt(id: saved.receipt.id))

    XCTAssertFalse(fixture.library.waitsForSignIn(waiting), "signed in: it waits for a connection")

    await fixture.provider.signOut()
    XCTAssertTrue(fixture.library.waitsForSignIn(waiting))
    XCTAssertFalse(fixture.library.waitsForSignIn(TestData.receipt()), "a stored receipt waits for nothing")
  }

  func testCorrectingTheDescriptionStoresTheNewFileBeforeDeletingTheOld() async throws {
    let receipt = TestData.receipt("Lana")
    let fixture = LibraryFixture(receipts: [receipt])

    let saved = try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny")

    XCTAssertEqual(saved.receipt.id, receipt.id)
    XCTAssertEqual(saved.receipt.purchaseDescription, "Lana a karabiny")
    XCTAssertEqual(saved.receipt.remoteFile.name, "2026-12-05_18-21_Lana_a_karabiny.pdf")
    XCTAssertEqual(fixture.provider.calls, [.upload(saved.receipt.remoteFile), .delete(receipt.remoteFile)])
    XCTAssertEqual(saved.receipt.supersededRemoteFiles, [])
  }

  func testOfflineTheOldFileStaysUntilTheNewOneIsStored() async throws {
    let receipt = TestData.receipt("Lana")
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.uploadOutcome = .pending

    let saved = try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny")

    XCTAssertEqual(saved.outcome, .pending)
    XCTAssertTrue(fixture.provider.deletedFiles.isEmpty)
    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.supersededRemoteFiles, [receipt.remoteFile])

    await fixture.library.refreshUploads()
    XCTAssertTrue(fixture.provider.deletedFiles.isEmpty, "still pending: the old file must stay")

    fixture.provider.statuses[saved.receipt.remoteFile] = .stored
    await fixture.library.refreshUploads()

    XCTAssertEqual(fixture.provider.deletedFiles, [receipt.remoteFile])
    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.supersededRemoteFiles, [])
    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.uploadState, .uploaded)
  }

  func testAFailedUploadOfTheNewFileKeepsTheOldOne() async throws {
    let receipt = TestData.receipt("Lana")
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.failsToUpload = true

    _ = try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny")

    XCTAssertTrue(fixture.provider.deletedFiles.isEmpty)
    XCTAssertEqual(fixture.library.receipt(id: receipt.id)?.supersededRemoteFiles, [receipt.remoteFile])
  }

  func testAMissingRemoteFileIsUploadedAgainFromThePhone() async throws {
    let fixture = LibraryFixture()
    fixture.provider.failsToUpload = true
    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    fixture.provider.failsToUpload = false
    await fixture.library.refreshUploads()

    XCTAssertEqual(fixture.provider.uploadedFiles, [saved.receipt.remoteFile])
    XCTAssertEqual(fixture.library.receipt(id: saved.receipt.id)?.uploadState, .uploaded)
  }

  func testDeletingAReceiptWithAnOldFileStillWaitingDeletesBoth() async throws {
    let receipt = TestData.receipt("Lana")
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.provider.uploadOutcome = .pending
    let saved = try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny")

    try await fixture.library.delete(id: receipt.id)
    await fixture.library.refreshUploads()

    XCTAssertEqual(Set(fixture.provider.deletedFiles), [saved.receipt.remoteFile, receipt.remoteFile])
    XCTAssertEqual(fixture.store.deletedIds, [receipt.id])
  }

  func testANewScanKeepsTheReceiptsNameWhenTheDescriptionStays() async throws {
    let receipt = TestData.receipt("Káva")
    let fixture = LibraryFixture(receipts: [receipt])
    let newPage = TestData.scan(at: TestData.date(2026, 12, 6, 9, 0))

    let saved = try await fixture.library.replaceScan(of: receipt.id, with: newPage, purchaseDescription: "Káva")

    XCTAssertEqual(saved.receipt.page, newPage)
    XCTAssertEqual(saved.receipt.createdAt, receipt.createdAt)
    XCTAssertEqual(saved.receipt.remoteFile, receipt.remoteFile)
    XCTAssertTrue(fixture.provider.deletedFiles.isEmpty)
    XCTAssertEqual(fixture.library.receipts.count, 1)
  }

  func testAMissingReceiptCannotBeDeleted() async {
    let fixture = LibraryFixture()

    do {
      try await fixture.library.delete(id: UUID())
      XCTFail("delete should have thrown")
    } catch {
      XCTAssertEqual(error as? ReceiptLibraryError, .receiptNotFound)
      XCTAssertTrue(fixture.provider.deletedFiles.isEmpty)
    }
  }
}
