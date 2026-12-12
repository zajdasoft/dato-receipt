import Foundation
@testable import DatoReceipt

enum TestData {
  static let timeZone = TimeZone(identifier: "Europe/Prague") ?? .current
  static let fileNaming = ReceiptFileNameBuilder(timeZone: timeZone)
  /// The id of `FakeStorageProvider` unless a test gives it another.
  static let providerId = StorageProviderID(rawValue: "fake")

  /// A date in Prague time.
  static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
  }

  static let saturdayEvening = date(2026, 12, 5, 18, 21)

  static func scan(at capturedAt: Date = saturdayEvening, lengthInCentimetres: Int = 33) -> ScannedPage {
    ScannedPage(id: UUID(), source: .scanner, capturedAt: capturedAt, lengthInCentimetres: lengthInCentimetres)
  }

  static func photo(at capturedAt: Date = saturdayEvening) -> ScannedPage {
    ScannedPage(id: UUID(), source: .camera, capturedAt: capturedAt, lengthInCentimetres: nil)
  }

  static func receipt(
    _ purchaseDescription: String = "Lana a karabiny na zakázku Novák",
    createdAt: Date = saturdayEvening,
    uploadState: UploadState = .uploaded
  ) -> Receipt {
    Receipt(
      id: UUID(),
      purchaseDescription: purchaseDescription,
      createdAt: createdAt,
      page: scan(at: createdAt),
      remoteFile: RemoteFile(
        folder: fileNaming.folder(for: createdAt, template: .standard),
        name: fileNaming.fileName(purchaseDescription: purchaseDescription, createdAt: createdAt, takenNames: []),
        providerId: providerId
      ),
      uploadState: uploadState
    )
  }
}

/// A library over fakes, with the fakes at hand for assertions. `provider`
/// is the active storage provider unless `active` says otherwise.
@MainActor
struct LibraryFixture {
  let store: FakeReceiptStore
  let provider = FakeStorageProvider()
  let pdfComposer = FakePDFComposer()
  let storage: StorageProviderRegistry
  let library: ReceiptLibrary

  init(
    receipts: [Receipt] = [],
    extraProviders: [FakeStorageProvider] = [],
    active: StorageProviderID? = TestData.providerId
  ) {
    store = FakeReceiptStore(receipts: receipts)
    storage = StorageProviderRegistry(providers: [provider] + extraProviders, defaults: nil, initial: active)
    library = ReceiptLibrary(
      store: store,
      pdfComposer: pdfComposer,
      storage: storage,
      fileNaming: TestData.fileNaming
    )
  }
}
