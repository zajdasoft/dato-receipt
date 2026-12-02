import XCTest
@testable import DatoReceipt

final class LocalizationTests: XCTestCase {
  func testCzechAndEnglishCarryTheSameCompleteSetOfKeys() {
    let czech = LocalizationCatalog.entries(language: "cs")
    let english = LocalizationCatalog.entries(language: "en")

    XCTAssertGreaterThan(czech.count, 60)
    XCTAssertEqual(Set(czech.keys), Set(english.keys))
    for (key, value) in czech {
      if let text = value as? String {
        XCTAssertFalse(text.isEmpty, "cs \(key)")
      }
    }
    for (key, value) in english {
      if let text = value as? String {
        XCTAssertFalse(text.isEmpty, "en \(key)")
      }
    }
  }

  func testACzechPhoneGetsCzechAndEveryOtherLanguageGetsEnglish() {
    let available = Bundle.main.localizations

    XCTAssertEqual(Bundle.main.developmentLocalization, "en")
    XCTAssertEqual(Bundle.preferredLocalizations(from: available, forPreferences: ["cs-CZ"]).first, "cs")
    XCTAssertEqual(Bundle.preferredLocalizations(from: available, forPreferences: ["en-GB"]).first, "en")
    XCTAssertEqual(Bundle.preferredLocalizations(from: available, forPreferences: ["de-DE"]).first, "en")
    XCTAssertEqual(Bundle.preferredLocalizations(from: available, forPreferences: ["sk-SK"]).first, "en")
  }

  func testEnglishStatusLabels() {
    let expected: [ReceiptStatus: String] = [
      .reading: "Reading…",
      .needsReview: "Review",
      .storedOnPhone: "Waiting for signal · keep the paper",
      .uploaded: "Uploaded",
    ]

    for status in ReceiptStatus.allCases {
      XCTAssertEqual(LocalizationCatalog.text(forKey: status.label.key, language: "en"), expected[status], "\(status)")
    }
  }

  func testEnglishOfflineSaveKeepsThePaperAndOnlyUploadedSaysThrowItAway() {
    let receipt = TestReceipts.summary(id: "test-receipt", status: .storedOnPhone)
    let offline = SavedViewModel(saved: SavedReceipt(receipt: receipt, outcome: .storedOnPhoneOnly))
    let online = SavedViewModel(saved: SavedReceipt(receipt: receipt, outcome: .storedAndUploaded))

    XCTAssertEqual(
      LocalizationCatalog.text(forKey: offline.message.key, language: "en"),
      "I'll upload it when there's signal. Keep the paper for now."
    )
    XCTAssertFalse((LocalizationCatalog.text(forKey: offline.title.key, language: "en") ?? "").contains("throw"))
    XCTAssertTrue((LocalizationCatalog.text(forKey: online.title.key, language: "en") ?? "").contains("throw the paper away"))
  }
}
