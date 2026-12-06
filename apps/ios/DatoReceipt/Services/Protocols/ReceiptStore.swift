import Foundation

/// The receipts kept on the phone: the history and each receipt's PDF.
@MainActor
protocol ReceiptStore: AnyObject {
  /// Every saved receipt, newest first.
  var receipts: [Receipt] { get }

  func receipt(id: Receipt.ID) -> Receipt?

  /// Adds the receipt, or replaces the one with the same id.
  func save(_ receipt: Receipt) async throws

  /// Keeps the receipt's PDF, replacing an earlier one.
  func savePDF(_ pdf: Data, of id: Receipt.ID) async throws

  /// The PDF kept for the receipt, if any.
  func pdfFile(of id: Receipt.ID) -> URL?

  /// Removes the receipt and its PDF.
  func delete(id: Receipt.ID) async throws
}
