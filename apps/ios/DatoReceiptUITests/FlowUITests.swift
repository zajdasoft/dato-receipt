import XCTest

/// The rules of the flow, clicked through against the sample services.
final class FlowUITests: UITestCase {
  /// Acceptance 13: Uložit stays disabled for empty or whitespace-only text.
  func testSaveStaysDisabledUntilTheDescriptionHoldsText() {
    continueAfterFailure = false
    let app = launchApp()
    scanUpToTheDescription(in: app)
    let save = app.buttons[AccessibilityIdentifier.Describe.save]

    XCTAssertFalse(save.isEnabled)
    XCTAssertTrue(app.staticTexts[AccessibilityIdentifier.Describe.saveHint].exists)
    save.tap()
    XCTAssertFalse(app.staticTexts[AccessibilityIdentifier.Done.title].exists)

    type("   ", in: app)
    XCTAssertFalse(save.isEnabled)

    type("Kava", in: app)
    XCTAssertTrue(save.isEnabled)
    XCTAssertFalse(app.staticTexts[AccessibilityIdentifier.Describe.saveHint].exists)
  }

  /// R1: without the remote copy it is not shown stored; no word about the paper (#16 acceptance 11).
  func testWithoutAConnectionItWaitsForSignal() {
    continueAfterFailure = false
    let app = launchApp(extraArguments: [LaunchArgument.sampleOffline])
    scanUpToTheDescription(in: app)
    type("Kancelarske potreby", in: app)
    app.buttons[AccessibilityIdentifier.Describe.save].tap()

    let title = waitFor(app.staticTexts[AccessibilityIdentifier.Done.title])
    let message = app.staticTexts[AccessibilityIdentifier.Done.message]
    XCTAssertTrue(title.label.contains("Uloženo v telefonu"), title.label)
    XCTAssertTrue(message.label.contains("až bude signál"), message.label)
    XCTAssertFalse(title.label.contains("Papír") || message.label.contains("Papír"), message.label)
    captureScreenshot(of: app, named: "05-ulozeno-offline")

    app.buttons[AccessibilityIdentifier.Done.backToReceipts].tap()
    XCTAssertTrue(waitFor(row(containing: "Kancelarske potreby", in: app)).label.contains("Čeká na nahrání"))
  }

  /// Acceptance 15: Odstranit asks first; keeping changes nothing, confirming removes the receipt.
  func testDeletingAsksFirst() {
    continueAfterFailure = false
    let app = launchApp()
    waitFor(row(containing: "Tankování", in: app)).tap()
    let moreActions = waitFor(app.buttons[AccessibilityIdentifier.Detail.moreActions])

    moreActions.tap()
    waitFor(app.buttons["Odstranit"]).tap()
    let alert = waitFor(app.alerts.firstMatch)
    XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "(OneDrive)")).firstMatch.exists)
    captureScreenshot(of: app, named: "06-detail-odstranit")
    alert.buttons["Nechat"].tap()
    XCTAssertTrue(waitFor(moreActions).exists)

    moreActions.tap()
    waitFor(app.buttons["Odstranit"]).tap()
    waitFor(app.alerts.firstMatch).buttons["Odstranit"].tap()

    _ = waitFor(app.buttons[AccessibilityIdentifier.Receipts.scan])
    XCTAssertFalse(row(containing: "Tankování", in: app).exists)
    XCTAssertTrue(row(containing: "Kancelářské potřeby", in: app).exists)
  }

  func testAPhotoGoesStraightToTheLegibilityCheck() {
    continueAfterFailure = false
    let app = launchApp()

    waitFor(app.buttons[AccessibilityIdentifier.Receipts.takePhoto]).tap()

    _ = waitFor(app.buttons[AccessibilityIdentifier.Review.accept])
    XCTAssertEqual(app.buttons[AccessibilityIdentifier.Review.retake].label, "Vyfotit znovu")
    app.buttons[AccessibilityIdentifier.Review.discard].tap()
    _ = waitFor(app.buttons[AccessibilityIdentifier.Receipts.scan])
  }

  /// Acceptance 4 and R1: "Na mém iPhonu" saves without an account and is not shown as a copy off the phone.
  func testOnThisPhoneSavesWithoutAnAccountAndIsNotACopyOffThePhone() {
    continueAfterFailure = false
    let app = launchApp(extraArguments: [LaunchArgument.sampleNoStorage])
    scanUpToTheDescription(in: app)
    type("Kava", in: app)
    app.buttons[AccessibilityIdentifier.Describe.save].tap()

    waitFor(app.buttons[AccessibilityIdentifier.Storage.choose(SampleStorageIdentifier.onThisPhone)]).tap()

    let title = waitFor(app.staticTexts[AccessibilityIdentifier.Done.title])
    let message = app.staticTexts[AccessibilityIdentifier.Done.message]
    XCTAssertTrue(title.label.contains("Uloženo do složky"), title.label)
    XCTAssertTrue(message.label.contains("Kopie mimo telefon zatím není"), message.label)
    XCTAssertFalse(title.label.contains("Papír") || message.label.contains("Papír"), message.label)
    captureScreenshot(of: app, named: "05-ulozeno-v-telefonu")
  }

  /// #21 acceptance 4 on the sample: the operator's folder template, and Uloženo shows the real path.
  func testTheFolderTemplateDecidesWhereTheReceiptGoes() {
    continueAfterFailure = false
    let app = launchApp()
    waitFor(app.buttons[AccessibilityIdentifier.Receipts.settings]).tap()

    let field = waitFor(app.textFields[AccessibilityIdentifier.Settings.folderTemplate])
    field.tap()
    field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
    field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40))
    field.typeText("Accounting/{YYYY}/invoices/{MM}/accepted\n")
    let location = app.staticTexts[AccessibilityIdentifier.Storage.location]
    XCTAssertTrue(
      location.waitForExistence(timeout: timeout) && location.label.contains("OneDrive › Accounting › "),
      location.label
    )
    captureScreenshot(of: app, named: "07-nastaveni-sablona")
    app.buttons[AccessibilityIdentifier.Settings.back].tap()

    scanUpToTheDescription(in: app)
    type("Kava", in: app)
    app.buttons[AccessibilityIdentifier.Describe.save].tap()

    let saved = waitFor(app.descendants(matching: .any).matching(identifier: AccessibilityIdentifier.Done.location).firstMatch)
    XCTAssertTrue(saved.label.contains("OneDrive › Accounting › "), saved.label)
    XCTAssertTrue(saved.label.hasSuffix(" › accepted"), saved.label)
    captureScreenshot(of: app, named: "05-ulozeno-sablona")
  }

  /// #21 review fixes, acceptance 3 on the sample: a character OneDrive refuses is refused, and the line says which.
  func testAFolderTemplateWithACharacterOneDriveRefusesSaysWhy() {
    continueAfterFailure = false
    let app = launchApp()
    waitFor(app.buttons[AccessibilityIdentifier.Receipts.settings]).tap()

    let field = waitFor(app.textFields[AccessibilityIdentifier.Settings.folderTemplate])
    field.tap()
    field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
    field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40))
    field.typeText("Accounting/{YYYY}/12:30\n")

    let problem = waitFor(app.staticTexts[AccessibilityIdentifier.Settings.folderTemplateProblem])
    XCTAssertTrue(problem.label.contains("„:“"), problem.label)
    captureScreenshot(of: app, named: "07-nastaveni-sablona-znak")
  }

  /// Acceptance 5 on the sample: Odhlásit turns into Přihlásit, and the next save asks again.
  func testSigningOutAsksAgainOnTheNextSave() {
    continueAfterFailure = false
    let app = launchApp()
    waitFor(app.buttons[AccessibilityIdentifier.Receipts.settings]).tap()

    waitFor(app.buttons[AccessibilityIdentifier.Storage.signOut(SampleStorageIdentifier.oneDrive)]).tap()
    waitFor(app.buttons[AccessibilityIdentifier.Storage.signIn(SampleStorageIdentifier.oneDrive)])
    captureScreenshot(of: app, named: "07-nastaveni-odhlaseno")
    app.buttons[AccessibilityIdentifier.Settings.back].tap()

    scanUpToTheDescription(in: app)
    type("Kava", in: app)
    app.buttons[AccessibilityIdentifier.Describe.save].tap()
    waitFor(app.buttons[AccessibilityIdentifier.Storage.signIn(SampleStorageIdentifier.oneDrive)])
  }
}
