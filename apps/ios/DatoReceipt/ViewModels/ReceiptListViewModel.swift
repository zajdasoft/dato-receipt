import Foundation
import Observation

/// Which screen a receipt row opens.
enum ReceiptOpenAction: Hashable, Sendable {
  case reading
  case verification(receiptId: String)
}

struct ReceiptRow: Hashable, Sendable, Identifiable {
  let id: String
  let title: String
  let subtitle: String
  let amount: String?
  let status: ReceiptStatus

  var openAction: ReceiptOpenAction? {
    switch status {
    case .reading:
      ReceiptOpenAction.reading
    case .needsReview:
      ReceiptOpenAction.verification(receiptId: id)
    case .storedOnPhone, .uploaded:
      nil
    }
  }
}

@MainActor
@Observable
final class ReceiptListViewModel {
  private(set) var toReview: [ReceiptRow] = []
  private(set) var done: [ReceiptRow] = []
  private(set) var scanner: ScannerInfo?

  private let provider: any ReceiptDataProvider

  init(provider: any ReceiptDataProvider) {
    self.provider = provider
  }

  var toReviewHeading: LocalizedStringResource {
    LocalizedStringResource("receipts.section.toReview \(toReview.count)")
  }

  var scannerChipText: LocalizedStringResource? {
    guard let scanner else {
      return nil
    }
    switch scanner.state {
    case .ready:
      return LocalizedStringResource("receipts.scannerChip.ready \(scanner.modelName)")
    }
  }

  func load() async {
    let summaries = await provider.receiptSummaries()
    scanner = await provider.scannerInfo()
    let rows = summaries.map { Self.row(for: $0) }
    toReview = rows.filter { $0.status.isAwaitingUser }
    done = rows.filter { !$0.status.isAwaitingUser }
  }

  private static func row(for summary: ReceiptSummary) -> ReceiptRow {
    let isReading = summary.status == .reading
    return ReceiptRow(
      id: summary.id,
      title: summary.merchantName ?? String(localized: "receipts.row.newReceipt"),
      subtitle: isReading
        ? String(localized: "receipts.row.justNow")
        : ReceiptFormatting.dayMonthAndTime(summary.capturedAt),
      amount: summary.total.map(ReceiptFormatting.currency),
      status: summary.status
    )
  }
}
