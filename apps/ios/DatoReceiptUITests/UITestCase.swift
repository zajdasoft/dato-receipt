import UIKit
import XCTest

/// Launching the app, finding things in it and saving screenshots, shared by the UI tests.
@MainActor
class UITestCase: XCTestCase {
  let timeout: TimeInterval = 10

  /// Launches the app in `language` on the sample services, so every run sees the same data.
  func launchApp(language: String = "cs", locale: String = "cs_CZ", extraArguments: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale, LaunchArgument.sampleServices]
      + extraArguments
    app.launch()
    return app
  }

  @discardableResult
  func waitFor(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
    XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(element) did not appear", file: file, line: line)
    return element
  }

  /// The history row whose text contains `text`.
  func row(containing text: String, in app: XCUIApplication) -> XCUIElement {
    app.buttons
      .matching(NSPredicate(format: "identifier BEGINSWITH %@", AccessibilityIdentifier.Receipts.rowPrefix))
      .matching(NSPredicate(format: "label CONTAINS %@", text))
      .firstMatch
  }

  /// From the receipts list through the scan to the description screen.
  func scanUpToTheDescription(in app: XCUIApplication) {
    waitFor(app.buttons[AccessibilityIdentifier.Receipts.scan]).tap()
    waitFor(app.buttons[AccessibilityIdentifier.Scan.sampleInsert]).tap()
    waitFor(app.buttons[AccessibilityIdentifier.Review.accept]).tap()
    _ = waitFor(app.buttons[AccessibilityIdentifier.Describe.save])
  }

  func type(_ text: String, in app: XCUIApplication) {
    let textView = waitFor(app.textViews.firstMatch)
    textView.tap()
    textView.typeText(text)
  }

  /// Saves a screenshot to the result bundle. With `appearance` given, fails
  /// unless the screen's background shows that appearance; a screenshot that
  /// cannot be measured fails as well.
  func captureScreenshot(
    of app: XCUIApplication,
    named name: String,
    appearance: XCUIDevice.Appearance? = nil,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let screenshot = app.screenshot()
    let attachment = XCTAttachment(screenshot: screenshot)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
    guard let appearance else {
      return
    }
    guard let brightness = ScreenshotBrightness.background(of: screenshot.image) else {
      XCTFail("\(name): the background brightness could not be measured", file: file, line: line)
      return
    }
    switch appearance {
    case .dark:
      XCTAssertLessThan(brightness, 0.25, "\(name) is not dark (background brightness \(brightness))", file: file, line: line)
    default:
      XCTAssertGreaterThan(brightness, 0.75, "\(name) is not light (background brightness \(brightness))", file: file, line: line)
    }
  }
}
