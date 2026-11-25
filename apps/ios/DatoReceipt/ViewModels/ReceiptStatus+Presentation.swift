import Foundation

/// The colour family a state is shown in.
enum StatusTone: Hashable, Sendable {
  case inProgress
  case attention
  case success
}

extension ReceiptStatus {
  var label: LocalizedStringResource {
    switch self {
    case .reading:
      LocalizedStringResource("receipt.status.reading")
    case .needsReview:
      LocalizedStringResource("receipt.status.needsReview")
    case .storedOnPhone:
      LocalizedStringResource("receipt.status.storedOnPhone")
    case .uploaded:
      LocalizedStringResource("receipt.status.uploaded")
    }
  }

  var tone: StatusTone {
    switch self {
    case .reading:
      .inProgress
    case .needsReview, .storedOnPhone:
      .attention
    case .uploaded:
      .success
    }
  }

  /// Whether the receipt still waits for the user (reading or verification).
  var isAwaitingUser: Bool {
    switch self {
    case .reading, .needsReview:
      true
    case .storedOnPhone, .uploaded:
      false
    }
  }
}

extension PaymentMethod {
  var label: LocalizedStringResource {
    switch self {
    case .card:
      LocalizedStringResource("payment.card")
    case .cash:
      LocalizedStringResource("payment.cash")
    }
  }
}

extension DoubtReason {
  var message: LocalizedStringResource {
    switch self {
    case .quantityUncertain:
      LocalizedStringResource("doubt.quantityUncertain")
    }
  }
}
