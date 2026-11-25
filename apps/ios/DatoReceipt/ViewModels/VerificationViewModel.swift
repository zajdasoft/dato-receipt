import Foundation
import Observation

/// The verification screen: Potvrdit stays disabled until every field the
/// checks doubt has been looked at (R8, design.md Verification).
@MainActor
@Observable
final class VerificationViewModel {
  let receiptId: String
  private(set) var receipt: ReceiptDetail?
  private(set) var reviewedFields: Set<ReceiptField> = []
  private(set) var isConfirming = false

  private let provider: any ReceiptDataProvider

  init(receiptId: String, provider: any ReceiptDataProvider) {
    self.receiptId = receiptId
    self.provider = provider
  }

  var pendingDoubtfulFields: [DoubtfulField] {
    guard let receipt else {
      return []
    }
    return receipt.doubtfulFields.filter { !reviewedFields.contains($0.field) }
  }

  var canConfirm: Bool {
    receipt != nil && pendingDoubtfulFields.isEmpty && !isConfirming
  }

  var remainingFieldsHint: LocalizedStringResource {
    LocalizedStringResource("verification.remainingFields \(pendingDoubtfulFields.count)")
  }

  var companyLine: LocalizedStringResource? {
    guard let receipt else {
      return nil
    }
    if receipt.isCompanyVerified {
      return LocalizedStringResource("verification.merchant.verified \(receipt.companyNumber)")
    }
    return LocalizedStringResource("verification.merchant.companyNumber \(receipt.companyNumber)")
  }

  func load() async {
    receipt = await provider.receiptDetail(id: receiptId)
  }

  /// The doubt still shown on `field`, or `nil` once it is reviewed or was never doubted.
  func pendingDoubt(for field: ReceiptField) -> DoubtfulField? {
    pendingDoubtfulFields.first { $0.field == field }
  }

  func markReviewed(_ field: ReceiptField) {
    guard pendingDoubt(for: field) != nil else {
      return
    }
    reviewedFields.insert(field)
  }

  func itemTitle(_ item: LineItem) -> LocalizedStringResource {
    guard item.quantity > 1 else {
      return LocalizedStringResource("verification.item.single \(item.name)")
    }
    let unitPrice = ReceiptFormatting.amount(item.unitPrice)
    return LocalizedStringResource("verification.item.quantity \(item.name) \(item.quantity) \(unitPrice)")
  }

  /// Confirms the receipt as the user verified it; `nil` while a doubtful field is unreviewed.
  func confirm() async -> SavedReceipt? {
    guard canConfirm, let receipt else {
      return nil
    }
    isConfirming = true
    defer { isConfirming = false }
    let request = ReceiptConfirmationRequest(receiptId: receipt.id, reviewedFields: reviewedFields, confirmedAt: Date())
    let outcome = await provider.confirmReceipt(request)
    return SavedReceipt(receipt: receipt.summary(status: outcome.resultingStatus), outcome: outcome)
  }
}
