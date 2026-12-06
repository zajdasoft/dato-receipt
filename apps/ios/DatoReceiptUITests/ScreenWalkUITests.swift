import XCTest

/// Walks all seven screens and saves a screenshot of each (acceptance 12),
/// starting with no storage chosen, so the first save asks where receipts go
/// and Nastavení shows Úložiště before and after (#16).
/// `ios.yml` runs the light walk with the simulator in light appearance and
/// the dark walk alone with it in dark appearance.
final class ScreenWalkUITests: UITestCase {
  func testEveryScreenInLightAppearance() {
    continueAfterFailure = false
    walkEveryScreen(screenshotSuffix: "", appearance: .light)
  }

  /// Run with the simulator in dark appearance (`xcrun simctl ui <device> appearance dark`);
  /// every screenshot must then show the dark palette.
  func testEveryScreenInDarkAppearance() {
    continueAfterFailure = false
    walkEveryScreen(screenshotSuffix: "-dark", appearance: .dark)
  }

  private func walkEveryScreen(screenshotSuffix suffix: String, appearance: XCUIDevice.Appearance) {
    let app = launchApp(extraArguments: [LaunchArgument.sampleNoStorage])

    let scan = waitFor(app.buttons[AccessibilityIdentifier.Receipts.scan])
    XCTAssertTrue(app.staticTexts["Účtenky"].exists)
    captureScreenshot(of: app, named: "01-ucty" + suffix, appearance: appearance)

    app.buttons[AccessibilityIdentifier.Receipts.settings].tap()
    let version = waitFor(app.staticTexts[AccessibilityIdentifier.Settings.version])
    XCTAssertEqual(version.label, "Dato Účtenky 0.2.0")
    XCTAssertTrue(app.staticTexts["Nastavení"].exists)
    captureScreenshot(of: app, named: "07-nastaveni" + suffix, appearance: appearance)
    app.buttons[AccessibilityIdentifier.Settings.back].tap()

    waitFor(scan).tap()
    let sampleInsert = waitFor(app.buttons[AccessibilityIdentifier.Scan.sampleInsert])
    XCTAssertTrue(app.staticTexts["Vlož účtenku do skeneru"].exists)
    captureScreenshot(of: app, named: "02-skenovani" + suffix, appearance: appearance)
    sampleInsert.tap()

    let accept = waitFor(app.buttons[AccessibilityIdentifier.Review.accept])
    XCTAssertTrue(app.staticTexts["Je účtenka celá a čitelná?"].exists)
    captureScreenshot(of: app, named: "03-citelna" + suffix, appearance: appearance)
    accept.tap()

    let save = waitFor(app.buttons[AccessibilityIdentifier.Describe.save])
    XCTAssertFalse(save.isEnabled)
    captureScreenshot(of: app, named: "04-popis" + suffix, appearance: appearance)
    type("Lana a karabiny", in: app)
    XCTAssertTrue(save.isEnabled)
    save.tap()

    let chooseOneDrive = waitFor(app.buttons[AccessibilityIdentifier.Storage.choose(SampleStorageIdentifier.oneDrive)])
    XCTAssertTrue(app.staticTexts["Kam ukládat účtenky?"].exists)
    XCTAssertTrue(app.buttons[AccessibilityIdentifier.Storage.choose(SampleStorageIdentifier.onThisPhone)].exists)
    // A sheet: the left-edge pixel the appearance check reads may be the dimmed screen behind it.
    captureScreenshot(of: app, named: "04-popis-uloziste" + suffix)
    chooseOneDrive.tap()

    let title = waitFor(app.staticTexts[AccessibilityIdentifier.Done.title])
    XCTAssertTrue(title.label.contains("Papír můžeš vyhodit"), title.label)
    captureScreenshot(of: app, named: "05-ulozeno" + suffix, appearance: appearance)
    app.buttons[AccessibilityIdentifier.Done.backToReceipts].tap()

    waitFor(app.buttons[AccessibilityIdentifier.Receipts.settings]).tap()
    waitFor(app.buttons[AccessibilityIdentifier.Storage.signOut(SampleStorageIdentifier.oneDrive)])
    XCTAssertTrue(app.staticTexts[AccessibilityIdentifier.Storage.location].exists)
    captureScreenshot(of: app, named: "07-nastaveni-onedrive" + suffix, appearance: appearance)
    app.buttons[AccessibilityIdentifier.Settings.back].tap()

    waitFor(row(containing: "Tankování", in: app)).tap()
    let moreActions = waitFor(app.buttons[AccessibilityIdentifier.Detail.moreActions])
    XCTAssertTrue(app.staticTexts["Tankování, cesta do Brna"].exists)
    captureScreenshot(of: app, named: "06-detail" + suffix, appearance: appearance)

    moreActions.tap()
    _ = waitFor(app.buttons["Odstranit"])
    XCTAssertTrue(app.buttons["Opravit popis"].exists)
    XCTAssertTrue(app.buttons["Naskenovat znovu"].exists)
    captureScreenshot(of: app, named: "06-detail-menu" + suffix)
  }
}
