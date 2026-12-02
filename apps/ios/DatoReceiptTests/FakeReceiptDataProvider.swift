import Foundation
@testable import DatoReceipt

actor FakeReceiptDataProvider: ReceiptDataProvider {
  private let summaries: [ReceiptSummary]
  private let detail: ReceiptDetail?
  private let outcome: SaveOutcome
  private(set) var confirmations: [ReceiptConfirmationRequest] = []

  init(summaries: [ReceiptSummary] = [], detail: ReceiptDetail? = nil, outcome: SaveOutcome = .storedAndUploaded) {
    self.summaries = summaries
    self.detail = detail
    self.outcome = outcome
  }

  func receiptSummaries() async -> [ReceiptSummary] {
    summaries
  }

  func scannerInfo() async -> ScannerInfo {
    ScannerInfo(
      vendorName: "Epson",
      modelName: "DS-80W",
      state: .ready,
      powerSource: .carUsb,
      connection: .scannerWifi,
      maximumPaperLengthMillimeters: 1829
    )
  }

  func readingProgress() async -> ReadingProgress {
    ReadingProgress(receiptId: detail?.id ?? "", steps: [])
  }

  func receiptDetail(id: String) async -> ReceiptDetail? {
    detail?.id == id ? detail : nil
  }

  func confirmReceipt(_ request: ReceiptConfirmationRequest) async -> SaveOutcome {
    confirmations.append(request)
    return outcome
  }

  func currentNetworkName() async -> String? {
    nil
  }

  func joinNetwork(name: String, password: String) async {}
}

enum TestReceipts {
  static let issuedAt = Date(timeIntervalSince1970: 1_792_000_000)

  static func detail(doubtfulLineItemIds: [Int]) -> ReceiptDetail {
    let lineItems = (1...3).map { id in
      LineItem(id: id, name: "Item \(id)", quantity: 1, unitPrice: Money(minorUnits: 10_000), total: Money(minorUnits: 10_000))
    }
    return ReceiptDetail(
      id: "test-receipt",
      merchantName: "Test Merchant s.r.o.",
      merchantShortName: "Test Merchant",
      companyNumber: "47117559",
      isCompanyVerified: true,
      issuedAt: issuedAt,
      paymentMethod: .card,
      lineItems: lineItems,
      vatBreakdown: [VatBreakdown(ratePercent: 21, base: Money(minorUnits: 24_793), vat: Money(minorUnits: 5_207))],
      total: Money(minorUnits: 30_000),
      totalsMatch: true,
      doubtfulFields: doubtfulLineItemIds.map { DoubtfulField(field: .lineItem($0), reason: .quantityUncertain) }
    )
  }

  static func summary(id: String, status: ReceiptStatus, merchantName: String? = "Test Merchant") -> ReceiptSummary {
    ReceiptSummary(
      id: id,
      merchantName: merchantName,
      capturedAt: issuedAt,
      total: merchantName == nil ? nil : Money(minorUnits: 30_000),
      status: status
    )
  }
}

enum LocalizationCatalog {
  /// The text the compiled String Catalog holds for `key` in `language`, or `nil` when it has none.
  static func text(forKey key: String, language: String) -> String? {
    guard let bundle = bundle(for: language) else {
      return nil
    }
    let missing = "\u{FFFF}missing"
    let value = bundle.localizedString(forKey: key, value: missing, table: "Localizable")
    return value == missing ? nil : value
  }

  /// Every compiled entry of `language`: plain strings and plural rules, keyed by catalog key.
  static func entries(language: String) -> [String: Any] {
    guard let bundle = bundle(for: language) else {
      return [:]
    }
    var entries: [String: Any] = [:]
    for fileExtension in ["strings", "stringsdict"] {
      guard
        let url = bundle.url(forResource: "Localizable", withExtension: fileExtension),
        let dictionary = NSDictionary(contentsOf: url) as? [String: Any]
      else {
        continue
      }
      entries.merge(dictionary) { current, _ in current }
    }
    return entries
  }

  private static func bundle(for language: String) -> Bundle? {
    guard let path = Bundle.main.path(forResource: language, ofType: "lproj") else {
      return nil
    }
    return Bundle(path: path)
  }
}
