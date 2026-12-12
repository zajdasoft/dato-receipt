import XCTest
@testable import DatoReceipt

final class LocalizationTests: XCTestCase {
  func testCzechAndEnglishCarryTheSameCompleteSetOfKeys() {
    let czech = LocalizationCatalog.entries(language: "cs")
    let english = LocalizationCatalog.entries(language: "en")

    XCTAssertGreaterThan(czech.count, 50)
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

  func testUploadStatesReadAsInTheDesign() {
    let expected: [UploadState: (czech: String, english: String)] = [
      .uploading: ("Nahrává se…", "Uploading…"),
      .uploaded: ("Uloženo", "Saved"),
      .waitingForUpload: ("Čeká na nahrání", "Waiting to upload"),
    ]

    for (state, texts) in expected {
      XCTAssertEqual(LocalizationCatalog.text(forKey: state.label.key, language: "cs"), texts.czech)
      XCTAssertEqual(LocalizationCatalog.text(forKey: state.label.key, language: "en"), texts.english)
    }
  }

  func testNoTextSaysError() {
    for language in ["cs", "en"] {
      for (key, value) in LocalizationCatalog.entries(language: language) {
        let text = String(describing: value).lowercased()
        for word in ["chyba", "chybě", "error", "fail"] {
          XCTAssertFalse(text.contains(word), "\(language) \(key): \(text)")
        }
      }
    }
  }
}
