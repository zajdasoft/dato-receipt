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

  /// Build-13 UAT: signed out reads differently from waiting for a connection.
  func testWaitingForSignInReadsDifferentlyFromWaitingForUpload() {
    let signIn = UploadState.waitingForUpload.label(waitsForSignIn: true)
    let upload = UploadState.waitingForUpload.label(waitsForSignIn: false)

    XCTAssertEqual(upload.key, UploadState.waitingForUpload.label.key)
    XCTAssertEqual(LocalizationCatalog.text(forKey: signIn.key, language: "cs"), "Čeká na přihlášení")
    XCTAssertEqual(LocalizationCatalog.text(forKey: signIn.key, language: "en"), "Waiting for sign-in")
    XCTAssertEqual(UploadState.uploaded.label(waitsForSignIn: true).key, UploadState.uploaded.label.key)
  }

  /// Acceptance 11: the app says nothing about the paper; only the scanner's texts may.
  func testNoStorageTextMentionsThePaper() {
    let storagePrefixes = ["done.", "upload.state.", "detail.", "receipts.", "storage.", "settings.storage", "describe."]
    for language in ["cs", "en"] {
      for (key, value) in LocalizationCatalog.entries(language: language) where storagePrefixes.contains(where: key.hasPrefix) {
        let text = String(describing: value).lowercased()
        XCTAssertFalse(text.contains("papír"), "\(language) \(key): \(text)")
        XCTAssertFalse(text.contains("paper"), "\(language) \(key): \(text)")
      }
    }
  }

  /// #21 review fixes, acceptance 6: the scanner is on the phone's Wi-Fi or on its own, never on the iPhone's hotspot.
  func testNoTextMentionsTheHotspot() {
    for language in ["cs", "en"] {
      let infoPlist = LocalizationCatalog.entries(language: language, table: "InfoPlist")
      XCTAssertNotNil(infoPlist["NSLocalNetworkUsageDescription"], language)
      let texts = LocalizationCatalog.entries(language: language).merging(infoPlist) { current, _ in current }
      for (key, value) in texts {
        XCTAssertFalse(String(describing: value).lowercased().contains("hotspot"), "\(language) \(key): \(value)")
      }
    }
    let development = Bundle.main.object(forInfoDictionaryKey: "NSLocalNetworkUsageDescription") as? String
    XCTAssertFalse(development?.lowercased().contains("hotspot") ?? true, development ?? "missing")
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
