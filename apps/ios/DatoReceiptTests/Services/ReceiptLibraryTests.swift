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
    XCTAssertEqual(
      fixture.remoteStore.uploadedFiles,
      [RemoteFile(folder: ["Účtenky", "2026", "12"], name: "2026-12-05_18-21_Lana_a_karabiny.pdf")]
    )
    XCTAssertEqual(fixture.store.savedReceipts.map(\.uploadState), [.uploading, .uploaded])
    XCTAssertEqual(fixture.library.receipts, [saved.receipt])
  }

  func testWithoutAConnectionTheReceiptWaitsForUpload() async throws {
    let fixture = LibraryFixture()
    fixture.remoteStore.uploadOutcome = .waitingForConnection

    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(saved.outcome, .waitingForConnection)
    XCTAssertEqual(saved.receipt.uploadState, .waitingForUpload)
    XCTAssertEqual(fixture.library.receipts.first?.uploadState, .waitingForUpload)
  }

  func testTheSameDescriptionInTheSameMinuteGetsAUniqueName() async throws {
    let fixture = LibraryFixture()

    let first = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
    let second = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(first.receipt.remoteFile.name, "2026-12-05_18-21_Kava.pdf")
    XCTAssertEqual(second.receipt.remoteFile.name, "2026-12-05_18-21_Kava_2.pdf")
  }

  func testDeletingRemovesTheReceiptFromThePhoneAndTheRemoteStore() async throws {
    let receipt = TestData.receipt()
    let fixture = LibraryFixture(receipts: [receipt])

    try await fixture.library.delete(id: receipt.id)

    XCTAssertEqual(fixture.remoteStore.deletedFiles, [receipt.remoteFile])
    XCTAssertEqual(fixture.store.deletedIds, [receipt.id])
    XCTAssertTrue(fixture.library.receipts.isEmpty)
  }

  func testWhenTheRemoteStoreCannotDeleteThePhoneKeepsTheReceipt() async {
    let receipt = TestData.receipt()
    let fixture = LibraryFixture(receipts: [receipt])
    fixture.remoteStore.failsToDelete = true

    do {
      try await fixture.library.delete(id: receipt.id)
      XCTFail("delete should have thrown")
    } catch {
      XCTAssertEqual(fixture.library.receipts, [receipt])
    }
  }

  func testCorrectingTheDescriptionRenamesTheRemoteFile() async throws {
    let receipt = TestData.receipt("Lana")
    let fixture = LibraryFixture(receipts: [receipt])

    let saved = try await fixture.library.updateDescription(of: receipt.id, to: "Lana a karabiny")

    XCTAssertEqual(saved.receipt.id, receipt.id)
    XCTAssertEqual(saved.receipt.purchaseDescription, "Lana a karabiny")
    XCTAssertEqual(saved.receipt.remoteFile.name, "2026-12-05_18-21_Lana_a_karabiny.pdf")
    XCTAssertEqual(fixture.remoteStore.deletedFiles, [receipt.remoteFile])
    XCTAssertEqual(fixture.remoteStore.uploadedFiles, [saved.receipt.remoteFile])
  }

  func testANewScanReplacesThePageAndKeepsTheReceiptsNameWhenTheDescriptionStays() async throws {
    let receipt = TestData.receipt("Káva")
    let fixture = LibraryFixture(receipts: [receipt])
    let newPage = TestData.scan(at: TestData.date(2026, 12, 6, 9, 0))

    let saved = try await fixture.library.replaceScan(of: receipt.id, with: newPage, purchaseDescription: "Káva")

    XCTAssertEqual(saved.receipt.page, newPage)
    XCTAssertEqual(saved.receipt.createdAt, receipt.createdAt)
    XCTAssertEqual(saved.receipt.remoteFile, receipt.remoteFile)
    XCTAssertTrue(fixture.remoteStore.deletedFiles.isEmpty)
    XCTAssertEqual(fixture.library.receipts.count, 1)
  }

  func testAMissingReceiptCannotBeDeleted() async {
    let fixture = LibraryFixture()

    do {
      try await fixture.library.delete(id: UUID())
      XCTFail("delete should have thrown")
    } catch {
      XCTAssertEqual(error as? ReceiptLibraryError, .receiptNotFound)
      XCTAssertTrue(fixture.remoteStore.deletedFiles.isEmpty)
    }
  }
}
