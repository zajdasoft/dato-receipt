import Foundation
@testable import DatoReceipt

@MainActor
final class FakeReceiptStore: ReceiptStore {
  private(set) var receipts: [Receipt]
  private(set) var savedReceipts: [Receipt] = []
  private(set) var deletedIds: [Receipt.ID] = []
  private(set) var pendingRemoteDeletes: [RemoteFile] = []
  private var pdfFiles: [Receipt.ID: URL] = [:]
  var failsToDelete = false

  init(receipts: [Receipt] = []) {
    self.receipts = receipts
  }

  func receipt(id: Receipt.ID) -> Receipt? {
    receipts.first { $0.id == id }
  }

  func save(_ receipt: Receipt) async throws {
    savedReceipts.append(receipt)
    receipts.removeAll { $0.id == receipt.id }
    receipts.insert(receipt, at: 0)
  }

  /// Writes the PDF to the temporary folder, so the library can read it back.
  func savePDF(_ pdf: Data, of id: Receipt.ID) async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).pdf")
    try pdf.write(to: file)
    pdfFiles[id] = file
  }

  func pdfFile(of id: Receipt.ID) -> URL? {
    pdfFiles[id]
  }

  func savePendingRemoteDeletes(_ files: [RemoteFile]) async throws {
    pendingRemoteDeletes = files
  }

  func delete(id: Receipt.ID) async throws {
    if failsToDelete {
      throw FakeFailure.unavailable
    }
    deletedIds.append(id)
    receipts.removeAll { $0.id == id }
    pdfFiles[id] = nil
  }
}

enum FakeFailure: Error {
  case unavailable
}
