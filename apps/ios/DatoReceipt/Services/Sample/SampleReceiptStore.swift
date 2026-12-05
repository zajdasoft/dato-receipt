import Foundation
import Observation

/// A history kept in memory, starting with the receipts of the design.
@MainActor
@Observable
final class SampleReceiptStore: ReceiptStore {
  private(set) var receipts: [Receipt]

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

  func delete(id: Receipt.ID) async throws {
    receipts.removeAll { $0.id == id }
  }
}
