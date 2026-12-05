import Foundation

/// The receipts kept on the phone: the history.
@MainActor
protocol ReceiptStore: AnyObject {
  /// Every saved receipt, newest first.
  var receipts: [Receipt] { get }

  func receipt(id: Receipt.ID) -> Receipt?

  /// Adds the receipt, or replaces the one with the same id.
  func save(_ receipt: Receipt) async throws

  func delete(id: Receipt.ID) async throws
}
