import Foundation
import Observation

/// A history kept in memory, starting with the receipts of the design.
@MainActor
@Observable
final class SampleReceiptStore: ReceiptStore {
  private(set) var receipts: [Receipt]
  private(set) var pendingRemoteDeletes: [RemoteFile] = []
  @ObservationIgnored private var pdfs: [Receipt.ID: Data] = [:]

  init(receipts: [Receipt]) {
    self.receipts = receipts.sorted { $0.createdAt > $1.createdAt }
  }

  func receipt(id: Receipt.ID) -> Receipt? {
    receipts.first { $0.id == id }
  }

  func save(_ receipt: Receipt) async throws {
    receipts.removeAll { $0.id == receipt.id }
    receipts.append(receipt)
    receipts.sort { $0.createdAt > $1.createdAt }
  }

  func savePDF(_ pdf: Data, of id: Receipt.ID) async throws {
    pdfs[id] = pdf
  }

  /// Sample PDFs stay in memory; there is no file to show.
  func pdfFile(of id: Receipt.ID) -> URL? {
    nil
  }

  func savePendingRemoteDeletes(_ files: [RemoteFile]) async throws {
    pendingRemoteDeletes = files
  }

  func delete(id: Receipt.ID) async throws {
    receipts.removeAll { $0.id == id }
    pdfs[id] = nil
  }
}
