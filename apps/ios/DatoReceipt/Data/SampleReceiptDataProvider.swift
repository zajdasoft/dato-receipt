import Foundation

/// Sample data that lets the flow be clicked through before the scanner,
/// extraction and store exist. The Hornbach receipt is the one in the design.
struct SampleReceiptDataProvider: ReceiptDataProvider {
  enum Connectivity: Sendable {
    case online
    case offline
  }

  static let hornbachReceiptId = "sample-hornbach"
  static let readingReceiptId = "sample-reading"

  let connectivity: Connectivity

  func receiptSummaries() async -> [ReceiptSummary] {
    [
      Self.hornbach.summary(status: .needsReview),
      ReceiptSummary(
        id: Self.readingReceiptId,
        merchantName: nil,
        capturedAt: Date(),
        total: nil,
        status: .reading
      ),
      ReceiptSummary(
        id: "sample-fuel",
        merchantName: "ORLEN Benzina",
        capturedAt: Self.pragueDate(year: 2026, month: 10, day: 13, hour: 7, minute: 45),
        total: Money(minorUnits: 148_650),
        status: .uploaded
      ),
      ReceiptSummary(
        id: "sample-groceries",
        merchantName: "Lidl",
        capturedAt: Self.pragueDate(year: 2026, month: 10, day: 12, hour: 17, minute: 2),
        total: Money(minorUnits: 31_290),
        status: .storedOnPhone
      ),
    ]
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
    ReadingProgress(
      receiptId: Self.hornbachReceiptId,
      steps: [
        ReadingStep(kind: .scanComplete(lengthCentimeters: 33), state: .done),
        ReadingStep(kind: .textRecognized, state: .done),
        ReadingStep(kind: .itemsAndVat, state: .inProgress),
        ReadingStep(kind: .merchantFromRegister, state: .waiting),
      ]
    )
  }

  func receiptDetail(id: String) async -> ReceiptDetail? {
    id == Self.hornbachReceiptId ? Self.hornbach : nil
  }

  func confirmReceipt(_ request: ReceiptConfirmationRequest) async -> SaveOutcome {
    switch connectivity {
    case .online:
      return .storedAndUploaded
    case .offline:
      return .storedOnPhoneOnly
    }
  }

  func currentNetworkName() async -> String? {
    "Kancelář"
  }

  func joinNetwork(name: String, password: String) async {}

  private static let hornbach = ReceiptDetail(
    id: hornbachReceiptId,
    merchantName: "Hornbach Baumarkt CS spol. s r.o.",
    merchantShortName: "Hornbach Baumarkt CS",
    companyNumber: "47117559",
    isCompanyVerified: true,
    issuedAt: pragueDate(year: 2026, month: 10, day: 14, hour: 18, minute: 21),
    paymentMethod: .card,
    lineItems: [
      LineItem(id: 1, name: "Rázový utahovák", quantity: 1, unitPrice: Money(minorUnits: 379_000), total: Money(minorUnits: 379_000)),
      LineItem(id: 2, name: "Lano PA pracovní", quantity: 4, unitPrice: Money(minorUnits: 58_500), total: Money(minorUnits: 234_000)),
      LineItem(id: 3, name: "Lano ocelové Zn 4 mm", quantity: 1, unitPrice: Money(minorUnits: 26_900), total: Money(minorUnits: 26_900)),
      LineItem(id: 4, name: "Lano ocelové Zn 2/3 m", quantity: 1, unitPrice: Money(minorUnits: 18_000), total: Money(minorUnits: 18_000)),
      LineItem(id: 5, name: "Karabina hasičská", quantity: 5, unitPrice: Money(minorUnits: 10_500), total: Money(minorUnits: 52_500)),
    ],
    vatBreakdown: [
      VatBreakdown(ratePercent: 21, base: Money(minorUnits: 587_107), vat: Money(minorUnits: 123_293))
    ],
    total: Money(minorUnits: 710_400),
    totalsMatch: true,
    doubtfulFields: [DoubtfulField(field: .lineItem(2), reason: .quantityUncertain)]
  )

  private static func pragueDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
    let components = DateComponents(
      calendar: ReceiptFormatting.calendar,
      timeZone: ReceiptFormatting.timeZone,
      year: year,
      month: month,
      day: day,
      hour: hour,
      minute: minute
    )
    return components.date ?? .distantPast
  }
}
