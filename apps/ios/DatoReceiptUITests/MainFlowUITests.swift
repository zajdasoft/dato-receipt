import UIKit
import XCTest

@MainActor
final class MainFlowUITests: XCTestCase {
  private let timeout: TimeInterval = 10

  func testMainFlowCapturesEveryScreen() {
    continueAfterFailure = false
    walkMainFlow(in: launchApp(), screenshotSuffix: "", expectDark: false)
  }

  /// Run with the simulator in dark appearance (`xcrun simctl ui <device> appearance dark`,
  /// as ios.yml does); every screenshot must then show the dark palette.
  func testMainFlowCapturesEveryScreenInDarkMode() {
    continueAfterFailure = false
    walkMainFlow(in: launchApp(appearance: .dark), screenshotSuffix: "-dark", expectDark: true)
  }

  private func walkMainFlow(in app: XCUIApplication, screenshotSuffix suffix: String, expectDark: Bool) {
    let scanWithScanner = app.buttons[AccessibilityIdentifier.Receipts.scanWithScanner]
    XCTAssertTrue(scanWithScanner.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts["Účtenky"].exists)
    captureScreenshot(of: app, named: "01-ucty" + suffix, expectDark: expectDark)

    app.buttons[AccessibilityIdentifier.Receipts.scannerChip].tap()
    let connect = app.buttons[AccessibilityIdentifier.Scanner.connect]
    XCTAssertTrue(connect.waitForExistence(timeout: timeout))
    captureScreenshot(of: app, named: "06-skener" + suffix, expectDark: expectDark)
    app.buttons[AccessibilityIdentifier.Scanner.back].tap()

    XCTAssertTrue(scanWithScanner.waitForExistence(timeout: timeout))
    scanWithScanner.tap()
    let simulateInsert = app.buttons[AccessibilityIdentifier.Scan.simulateInsert]
    XCTAssertTrue(simulateInsert.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts["Vlož účtenku do skeneru"].exists)
    captureScreenshot(of: app, named: "02-skenovani" + suffix, expectDark: expectDark)
    simulateInsert.tap()

    let toReview = app.buttons[AccessibilityIdentifier.Reading.toReview]
    XCTAssertTrue(toReview.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts["Čtu účtenku"].exists)
    captureScreenshot(of: app, named: "03-cteni" + suffix, expectDark: expectDark)
    toReview.tap()

    let confirm = app.buttons[AccessibilityIdentifier.Verification.confirm]
    XCTAssertTrue(confirm.waitForExistence(timeout: timeout))
    XCTAssertFalse(confirm.isEnabled)
    captureScreenshot(of: app, named: "04-kontrola" + suffix, expectDark: expectDark)

    doubtfulField(in: app).tap()
    XCTAssertTrue(confirm.isEnabled)
    captureScreenshot(of: app, named: "04-kontrola-zkontrolovano" + suffix, expectDark: expectDark)
    confirm.tap()

    let message = app.staticTexts[AccessibilityIdentifier.Saved.message]
    XCTAssertTrue(message.waitForExistence(timeout: timeout))
    XCTAssertTrue(app.staticTexts[AccessibilityIdentifier.Saved.title].label.contains("Papír můžeš vyhodit"))
    captureScreenshot(of: app, named: "05-ulozeno" + suffix, expectDark: expectDark)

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

  /// Saves a screenshot; with `expectDark` set, fails when the screen background
  /// does not show the expected appearance.
  private func captureScreenshot(of app: XCUIApplication, named name: String, expectDark: Bool? = nil) {
    let screenshot = app.screenshot()
    let attachment = XCTAttachment(screenshot: screenshot)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
    guard let expectDark else {
      return
    }
    let brightness = backgroundBrightness(of: screenshot.image)
    if expectDark {
      XCTAssertLessThan(brightness, 0.25, "\(name) is not dark (background brightness \(brightness))")
    } else {
      XCTAssertGreaterThan(brightness, 0.75, "\(name) is not light (background brightness \(brightness))")
    }
  }

  /// Brightness (0–1) of one pixel at the left edge, halfway down: always screen
  /// background, inside the 20 pt padding every screen keeps.
  private func backgroundBrightness(of image: UIImage) -> Double {
    guard let cgImage = image.cgImage else {
      return -1
    }
    let sampleX = 4
    let sampleY = cgImage.height / 2
    var pixel: [UInt8] = [0, 0, 0, 0]
    pixel.withUnsafeMutableBytes { buffer in
      guard
        let context = CGContext(
          data: buffer.baseAddress,
          width: 1,
          height: 1,
          bitsPerComponent: 8,
          bytesPerRow: 4,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
      else {
        return
      }
      context.draw(
        cgImage,
        in: CGRect(
          x: -CGFloat(sampleX),
          y: -CGFloat(cgImage.height - 1 - sampleY),
          width: CGFloat(cgImage.width),
          height: CGFloat(cgImage.height)
        )
      )
    }
    return (Double(pixel[0]) + Double(pixel[1]) + Double(pixel[2])) / (3 * 255)
  }
}
