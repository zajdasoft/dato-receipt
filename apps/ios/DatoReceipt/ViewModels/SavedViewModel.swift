import Foundation

enum SavedMessageTone: Hashable, Sendable {
  case secondary
  case attention
}

/// The saved screen. "Papír můžeš vyhodit" only once the receipt is stored on
/// the phone and uploaded; otherwise the user keeps the paper (R1).
struct SavedViewModel {
  let saved: SavedReceipt

  var title: LocalizedStringResource {
    switch saved.outcome {
    case .storedAndUploaded:
      LocalizedStringResource("saved.online.title")
    case .storedOnPhoneOnly:
      LocalizedStringResource("saved.offline.title")
    }
  }

  var message: LocalizedStringResource {
    switch saved.outcome {
    case .storedAndUploaded:
      LocalizedStringResource("saved.online.message")
    case .storedOnPhoneOnly:
      LocalizedStringResource("saved.offline.message")
    }
  }

  var messageTone: SavedMessageTone {
    switch saved.outcome {
    case .storedAndUploaded:
      .secondary
    case .storedOnPhoneOnly:
      .attention
    }
  }

  var merchantName: String {
    saved.receipt.merchantName ?? String(localized: "receipts.row.newReceipt")
  }

  var confirmationLine: LocalizedStringResource {
    let date = ReceiptFormatting.date(saved.receipt.capturedAt)
    return LocalizedStringResource("saved.confirmedByYou \(date)")
  }

  var total: String? {
    saved.receipt.total.map(ReceiptFormatting.currency)
  }
}
