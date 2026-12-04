import XCTest

@MainActor
final class MainFlowUITests: XCTestCase {
  private let timeout: TimeInterval = 10

  func testMainFlowCapturesEveryScreen() {
    continueAfterFailure = false
    walkMainFlow(in: launchApp(), screenshotSuffix: "")
  }

  func testMainFlowCapturesEveryScreenInDarkMode() {
    continueAfterFailure = false
    walkMainFlow(in: launchApp(appearance: .dark), screenshotSuffix: "-dark")
  }

  private func walkMainFlow(in app: XCUIApplication, screenshotSuffix suffix: String) {
    let scanWithScanner = app.buttons[AccessibilityIdentifier.Receipts.scanWithScanner]
    XCTAssertTrue(scanWithScanner.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts["Účtenky"].exists)
    captureScreenshot(of: app, named: "01-ucty" + suffix)

    app.buttons[AccessibilityIdentifier.Receipts.scannerChip].tap()
    let connect = app.buttons[AccessibilityIdentifier.Scanner.connect]
    XCTAssertTrue(connect.waitForExistence(timeout: timeout))
    captureScreenshot(of: app, named: "06-skener" + suffix)
    app.buttons[AccessibilityIdentifier.Scanner.back].tap()

    XCTAssertTrue(scanWithScanner.waitForExistence(timeout: timeout))
    scanWithScanner.tap()
    let simulateInsert = app.buttons[AccessibilityIdentifier.Scan.simulateInsert]
    XCTAssertTrue(simulateInsert.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts["Vlož účtenku do skeneru"].exists)
    captureScreenshot(of: app, named: "02-skenovani" + suffix)
    simulateInsert.tap()

    let toReview = app.buttons[AccessibilityIdentifier.Reading.toReview]
    XCTAssertTrue(toReview.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts["Čtu účtenku"].exists)
    captureScreenshot(of: app, named: "03-cteni" + suffix)
    toReview.tap()

    let confirm = app.buttons[AccessibilityIdentifier.Verification.confirm]
    XCTAssertTrue(confirm.waitForExistence(timeout: timeout))
    XCTAssertFalse(confirm.isEnabled)
    captureScreenshot(of: app, named: "04-kontrola" + suffix)

    doubtfulField(in: app).tap()
    XCTAssertTrue(confirm.isEnabled)
    captureScreenshot(of: app, named: "04-kontrola-zkontrolovano" + suffix)
    confirm.tap()

    let message = app.staticTexts[AccessibilityIdentifier.Saved.message]
    XCTAssertTrue(message.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts[AccessibilityIdentifier.Saved.title].label.contains("Papír můžeš vyhodit"))
    captureScreenshot(of: app, named: "05-ulozeno" + suffix)

    app.buttons[AccessibilityIdentifier.Saved.backToReceipts].tap()
    XCTAssertTrue(scanWithScanner.waitForExistence(timeout: timeout))
  }

  func testConfirmStaysDisabledUntilTheDoubtfulFieldIsReviewed() {
    continueAfterFailure = false
    let app = launchApp()

    let receiptToReview = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH %@", AccessibilityIdentifier.Receipts.rowPrefix)
    ).matching(NSPredicate(format: "label CONTAINS %@", "Zkontroluj")).firstMatch
    XCTAssertTrue(receiptToReview.waitForExistence(timeout: timeout))
    receiptToReview.tap()

    let confirm = app.buttons[AccessibilityIdentifier.Verification.confirm]
    XCTAssertTrue(confirm.waitForExistence(timeout: timeout))
    XCTAssertFalse(confirm.isEnabled)
    XCTAssertTrue(app.staticTexts[AccessibilityIdentifier.Verification.remainingHint].exists)

    confirm.tap()
    XCTAssertFalse(app.staticTexts[AccessibilityIdentifier.Saved.message].exists)

    doubtfulField(in: app).tap()
    XCTAssertTrue(confirm.isEnabled)
    XCTAssertFalse(app.staticTexts[AccessibilityIdentifier.Verification.remainingHint].exists)
  }

  func testOfflineSaveTellsTheUserToKeepThePaper() {
    continueAfterFailure = false
    let app = launchApp(extraArguments: [LaunchArgument.sampleOffline])

    let scanWithScanner = app.buttons[AccessibilityIdentifier.Receipts.scanWithScanner]
    XCTAssertTrue(scanWithScanner.waitForExistence(timeout: timeout))
    scanWithScanner.tap()
    app.buttons[AccessibilityIdentifier.Scan.simulateInsert].tap()
    let toReview = app.buttons[AccessibilityIdentifier.Reading.toReview]
    XCTAssertTrue(toReview.waitForExistence(timeout: timeout))
    toReview.tap()

    let confirm = app.buttons[AccessibilityIdentifier.Verification.confirm]
    XCTAssertTrue(confirm.waitForExistence(timeout: timeout))
    doubtfulField(in: app).tap()
    confirm.tap()

    let message = app.staticTexts[AccessibilityIdentifier.Saved.message]
    XCTAssertTrue(message.waitForExistence(timeout: timeout))
    XCTAssertTrue(message.label.contains("Papír si zatím nech"))
    XCTAssertFalse(app.staticTexts[AccessibilityIdentifier.Saved.title].label.contains("vyhodit"))
    captureScreenshot(of: app, named: "05-ulozeno-offline")
  }

  func testAnEnglishPhoneShowsTheEnglishInterface() {
    continueAfterFailure = false
    let app = launchApp(language: "en", locale: "en_GB")

    let scanWithScanner = app.buttons[AccessibilityIdentifier.Receipts.scanWithScanner]
    XCTAssertTrue(scanWithScanner.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts["Receipts"].exists)
    XCTAssertTrue(app.staticTexts["Scan with the scanner"].exists)
    captureScreenshot(of: app, named: "07-receipts-en")
  }

  func testAnyOtherLanguageFallsBackToEnglish() {
    continueAfterFailure = false
    let app = launchApp(language: "de", locale: "de_DE")

    let scanWithScanner = app.buttons[AccessibilityIdentifier.Receipts.scanWithScanner]
    XCTAssertTrue(scanWithScanner.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts["Receipts"].exists)
    XCTAssertFalse(app.staticTexts["Účtenky"].exists)
  }

  private func launchApp(
    language: String = "cs",
    locale: String = "cs_CZ",
    appearance: XCUIDevice.Appearance = .light,
    extraArguments: [String] = []
  ) -> XCUIApplication {
    XCUIDevice.shared.appearance = appearance
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale] + extraArguments
    app.launch()
    return app
  }

  private func doubtfulField(in app: XCUIApplication) -> XCUIElement {
    let field = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH %@", AccessibilityIdentifier.Verification.doubtfulFieldPrefix)
    ).firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: timeout))
    return field
  }

  private func captureScreenshot(of app: XCUIApplication, named name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
