import Foundation

/// An amount in Czech crowns, held in hellers so arithmetic stays exact.
struct Money: Hashable, Sendable {
  let minorUnits: Int

  var amount: Decimal {
    Decimal(minorUnits) / Decimal(100)
  }
}

/// Where a receipt is in its life, as the receipt list shows it.
enum ReceiptStatus: Hashable, Sendable, CaseIterable {
  case reading
  case needsReview
  case storedOnPhone
  case uploaded
}

/// One receipt as the receipt list shows it.
struct ReceiptSummary: Hashable, Sendable, Identifiable {
  let id: String
  let merchantName: String?
  let capturedAt: Date
  let total: Money?
  let status: ReceiptStatus
}

enum PaymentMethod: Hashable, Sendable {
  case card
  case cash
}

/// A field of the extracted receipt that a check can confirm or doubt.
enum ReceiptField: Hashable, Sendable {
  case merchant
  case date
  case paymentMethod
  case lineItem(Int)
  case total
}

/// Why the checks doubt a field.
enum DoubtReason: Hashable, Sendable {
  case quantityUncertain
}

struct DoubtfulField: Hashable, Sendable {
  let field: ReceiptField
  let reason: DoubtReason
}

struct LineItem: Hashable, Sendable, Identifiable {
  let id: Int
  let name: String
  let quantity: Int
  let unitPrice: Money
  let total: Money
}

struct VatBreakdown: Hashable, Sendable, Identifiable {
  let ratePercent: Int
  let base: Money
  let vat: Money

  var id: Int {
    ratePercent
  }
}

/// The extracted receipt the user verifies before confirming it.
struct ReceiptDetail: Hashable, Sendable {
  let id: String
  /// The legal name, as the register has it.
  let merchantName: String
  /// The name people know the shop by, as lists and cards show it.
  let merchantShortName: String
  let companyNumber: String
  let isCompanyVerified: Bool
  let issuedAt: Date
  let paymentMethod: PaymentMethod
  let lineItems: [LineItem]
  let vatBreakdown: [VatBreakdown]
  let total: Money
  let totalsMatch: Bool
  let doubtfulFields: [DoubtfulField]

  func summary(status: ReceiptStatus) -> ReceiptSummary {
    ReceiptSummary(id: id, merchantName: merchantShortName, capturedAt: issuedAt, total: total, status: status)
  }
}

/// Who vouched for a receipt.
enum Confirmer: Hashable, Sendable {
  /// The person using this phone; stands in until the app has accounts.
  case deviceUser
}

/// What the user vouched for when confirming a receipt: who, when, which
/// doubtful fields they looked at and which fields they changed (R8).
struct ReceiptConfirmationRequest: Hashable, Sendable {
  let receiptId: String
  let confirmedBy: Confirmer
  let confirmedAt: Date
  let reviewedFields: Set<ReceiptField>
  let editedFields: Set<ReceiptField>
}

/// Where a confirmed receipt ended up.
enum SaveOutcome: Hashable, Sendable {
  case storedAndUploaded
  case storedOnPhoneOnly

  var resultingStatus: ReceiptStatus {
    switch self {
    case .storedAndUploaded:
      .uploaded
    case .storedOnPhoneOnly:
      .storedOnPhone
    }
  }
}

struct SavedReceipt: Hashable, Sendable {
  let receipt: ReceiptSummary
  let outcome: SaveOutcome
}

enum ReadingStepKind: Hashable, Sendable {
  case scanComplete(lengthCentimeters: Int)
  case textRecognized
  case itemsAndVat
  case merchantFromRegister
}

enum ReadingStepState: Hashable, Sendable {
  case done
  case inProgress
  case waiting
}

struct ReadingStep: Hashable, Sendable, Identifiable {
  let kind: ReadingStepKind
  let state: ReadingStepState

  var id: ReadingStepKind {
    kind
  }
}

/// How far reading the newest scan has got.
struct ReadingProgress: Hashable, Sendable {
  let receiptId: String
  let steps: [ReadingStep]
}

enum ScannerState: Hashable, Sendable {
  case ready
}

enum ScannerPowerSource: Hashable, Sendable {
  case carUsb
}

enum ScannerConnection: Hashable, Sendable {
  case scannerWifi
}

struct ScannerInfo: Hashable, Sendable {
  let vendorName: String
  let modelName: String
  let state: ScannerState
  let powerSource: ScannerPowerSource
  let connection: ScannerConnection
  let maximumPaperLengthMillimeters: Int

  var displayName: String {
    [vendorName, modelName].joined(separator: " ")
  }
}
