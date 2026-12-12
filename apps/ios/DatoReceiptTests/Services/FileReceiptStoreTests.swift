import XCTest
@testable import DatoReceipt

@MainActor
final class FileReceiptStoreTests: XCTestCase {
  private func temporaryFolder() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("FileReceiptStoreTests-\(UUID().uuidString)", isDirectory: true)
  }

  func testTheHistoryAndItsPDFsSurviveARestart() async throws {
    let folder = temporaryFolder()
    let older = TestData.receipt("Káva", createdAt: TestData.date(2026, 12, 1, 8, 0))
    var newer = TestData.receipt("Lana a karabiny")
    newer.supersededRemoteFiles = [RemoteFile(folder: ["Účtenky", "2026", "12"], name: "old.pdf")]
    let store = try FileReceiptStore(folder: folder)

    try await store.save(older)
    try await store.save(newer)
    try await store.savePDF(Data("%PDF-1.7".utf8), of: newer.id)

    let reopened = try FileReceiptStore(folder: folder)
    XCTAssertEqual(reopened.receipts, [newer, older])
    let pdf = try XCTUnwrap(reopened.pdfFile(of: newer.id))
    XCTAssertEqual(try Data(contentsOf: pdf), Data("%PDF-1.7".utf8))
    XCTAssertNil(reopened.pdfFile(of: older.id))
  }

  /// Acceptance 10: remote deletes still to run survive a restart.
  func testRemoteDeletesStillToRunSurviveARestart() async throws {
    let folder = temporaryFolder()
    let files = [
      RemoteFile(folder: ["Účtenky", "2026", "12"], name: "a.pdf", providerId: TestData.providerId, reference: "item-1"),
      RemoteFile(folder: ["Účtenky", "2026", "12"], name: "b.pdf", providerId: TestData.providerId),
    ]
    let store = try FileReceiptStore(folder: folder)
    XCTAssertTrue(store.pendingRemoteDeletes.isEmpty)

    try await store.savePendingRemoteDeletes(files)

    XCTAssertEqual(store.pendingRemoteDeletes, files)
    XCTAssertEqual(try FileReceiptStore(folder: folder).pendingRemoteDeletes, files)

    try await store.savePendingRemoteDeletes([])
    XCTAssertTrue(try FileReceiptStore(folder: folder).pendingRemoteDeletes.isEmpty)
  }

  func testSavingAgainReplacesTheReceipt() async throws {
    let store = try FileReceiptStore(folder: temporaryFolder())
    var receipt = TestData.receipt(uploadState: .uploading)

    try await store.save(receipt)
    receipt.uploadState = .uploaded
    try await store.save(receipt)

    XCTAssertEqual(store.receipts, [receipt])
  }

  func testDeletingRemovesTheReceiptAndItsPDF() async throws {
    let folder = temporaryFolder()
    let store = try FileReceiptStore(folder: folder)
    let receipt = TestData.receipt()
    try await store.save(receipt)
    try await store.savePDF(Data("%PDF".utf8), of: receipt.id)

    try await store.delete(id: receipt.id)

    XCTAssertTrue(store.receipts.isEmpty)
    XCTAssertNil(store.pdfFile(of: receipt.id))
    XCTAssertTrue(try FileReceiptStore(folder: folder).receipts.isEmpty)
  }

  func testAnUnreadableIndexIsMovedAsideNotOverwritten() throws {
    let folder = temporaryFolder()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: folder.appendingPathComponent("index.json"))

    let store = try FileReceiptStore(folder: folder)

    XCTAssertTrue(store.receipts.isEmpty)
    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    XCTAssertTrue(names.contains { $0.hasPrefix("index-unreadable-") }, "\(names)")
  }
}
