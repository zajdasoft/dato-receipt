import XCTest

/// The app follows the phone's language: Czech on a Czech phone, English on any other.
final class LanguageUITests: UITestCase {
  func testAnEnglishPhoneShowsTheEnglishInterface() {
    continueAfterFailure = false
    let app = launchApp(language: "en", locale: "en_GB")

    let scan = waitFor(app.buttons[AccessibilityIdentifier.Receipts.scan])
    XCTAssertTrue(app.staticTexts["Receipts"].exists)
    XCTAssertTrue(scan.label.contains("DS-80W connected"), scan.label)
    XCTAssertTrue(app.buttons[AccessibilityIdentifier.Receipts.takePhoto].label.contains("Take a photo"))
    captureScreenshot(of: app, named: "08-receipts-en")
  }

  func testAnyOtherLanguageFallsBackToEnglish() {
    continueAfterFailure = false
    let app = launchApp(language: "de", locale: "de_DE")

    _ = waitFor(app.buttons[AccessibilityIdentifier.Receipts.scan])
    XCTAssertTrue(app.staticTexts["Receipts"].exists)
    XCTAssertFalse(app.staticTexts["Účtenky"].exists)
  }
}
