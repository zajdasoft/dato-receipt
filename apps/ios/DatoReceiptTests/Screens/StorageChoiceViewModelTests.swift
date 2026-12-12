import XCTest
@testable import DatoReceipt

/// Nastavení → Úložiště and the first-save question share this view model.
@MainActor
final class StorageChoiceViewModelTests: XCTestCase {
  private struct Subject {
    let viewModel: StorageChoiceViewModel
    let storage: StorageProviderRegistry
    let cloud: FakeStorageProvider
    let phone: FakeStorageProvider
  }

  private func makeSubject(active: StorageProviderID? = nil, cloudSignedIn: Bool = false) -> Subject {
    let cloud = FakeStorageProvider(id: StorageProviderID(rawValue: "cloud"), capabilities: [.needsSignIn, .confirmsStorage, .deletes])
    cloud.isReady = cloudSignedIn
    cloud.account = cloudSignedIn ? "jana@example.com" : nil
    let phone = FakeStorageProvider(id: StorageProviderID(rawValue: "phone"), capabilities: [.deletes])
    let storage = StorageProviderRegistry(providers: [cloud, phone], defaults: nil, initial: active)
    return Subject(
      viewModel: StorageChoiceViewModel(storage: storage, fileNaming: TestData.fileNaming, now: { TestData.saturdayEvening }),
      storage: storage,
      cloud: cloud,
      phone: phone
    )
  }

  func testEveryRegisteredProviderIsOfferedAndNoneIsChosenAtFirst() {
    let subject = makeSubject()

    XCTAssertEqual(subject.viewModel.options.map(\.id), [subject.cloud.id, subject.phone.id])
    XCTAssertFalse(subject.viewModel.options.contains { $0.isActive })
    XCTAssertNil(subject.viewModel.activeLocation)
    XCTAssertNil(subject.viewModel.activePath)
  }

  /// #21 acceptance 5: one storage at a time, visibly.
  func testExactlyOneStorageIsActiveAfterEachChoice() async {
    let subject = makeSubject(active: StorageProviderID(rawValue: "cloud"), cloudSignedIn: true)
    XCTAssertEqual(subject.viewModel.options.filter(\.isActive).map(\.id), [subject.cloud.id])

    await subject.viewModel.choose(subject.phone.id)
    XCTAssertEqual(subject.viewModel.options.filter(\.isActive).map(\.id), [subject.phone.id])

    await subject.viewModel.choose(subject.cloud.id)
    XCTAssertEqual(subject.viewModel.options.filter(\.isActive).map(\.id), [subject.cloud.id])
  }

  /// Signing in and out is a row of its own, for every provider with an account.
  func testSignInAndOutAreOnTheirOwnRow() {
    let signedOut = makeSubject(active: StorageProviderID(rawValue: "phone"))
    XCTAssertEqual(signedOut.viewModel.accounts.map(\.id), [signedOut.cloud.id])
    XCTAssertEqual(signedOut.viewModel.accounts.map(\.isSignedIn), [false])

    let signedIn = makeSubject(active: StorageProviderID(rawValue: "cloud"), cloudSignedIn: true)
    XCTAssertEqual(signedIn.viewModel.accounts.map(\.isSignedIn), [true])
    XCTAssertEqual(signedIn.viewModel.activeLocation?.key, "settings.storage.location %@")
  }

  func testTheActivePathShowsTheTemplateExpandedForNow() async throws {
    let subject = makeSubject(active: StorageProviderID(rawValue: "cloud"), cloudSignedIn: true)
    subject.viewModel.templateDraft = "Accounting/{YYYY}/invoices/{MM}/accepted"

    subject.viewModel.saveTemplate()

    XCTAssertNil(subject.viewModel.templateProblem)
    XCTAssertEqual(subject.storage.folderTemplate(for: subject.cloud.id).text, "Accounting/{YYYY}/invoices/{MM}/accepted")
    XCTAssertEqual(subject.storage.folderTemplate(for: subject.phone.id), .standard)
    XCTAssertEqual(subject.viewModel.activePath, "OneDrive › Accounting › 2026 › invoices › 12 › accepted")
  }

  func testAnInvalidTemplateIsNotSavedAndSaysWhy() {
    let subject = makeSubject(active: StorageProviderID(rawValue: "cloud"), cloudSignedIn: true)
    subject.viewModel.templateDraft = "/Accounting//{YYYY}"

    subject.viewModel.saveTemplate()

    XCTAssertEqual(subject.viewModel.templateProblem, .leadingSlash)
    XCTAssertEqual(subject.viewModel.templateProblem?.message.key, "settings.storage.template.problem.leadingSlash")
    XCTAssertEqual(subject.storage.folderTemplate(for: subject.cloud.id), .standard)
  }

  /// #21 review fixes, acceptance 3: the message names the character OneDrive refuses.
  func testACharacterOneDriveRefusesIsNotSavedAndNamed() {
    let subject = makeSubject(active: StorageProviderID(rawValue: "cloud"), cloudSignedIn: true)
    subject.viewModel.templateDraft = "Accounting/{YYYY}/12:30"

    subject.viewModel.saveTemplate()

    XCTAssertEqual(subject.viewModel.templateProblem, .refusedCharacter(":"))
    XCTAssertEqual(subject.viewModel.templateProblem?.message.key, "settings.storage.template.problem.character %@")
    XCTAssertEqual(subject.storage.folderTemplate(for: subject.cloud.id), .standard)
  }

  func testAFolderEndingInAPeriodIsNotSavedAndSaysWhy() {
    let subject = makeSubject(active: StorageProviderID(rawValue: "cloud"), cloudSignedIn: true)
    subject.viewModel.templateDraft = "Accounting/{YYYY}/Firma s.r.o."

    subject.viewModel.saveTemplate()

    XCTAssertEqual(subject.viewModel.templateProblem, .folderEnding)
    XCTAssertEqual(subject.viewModel.templateProblem?.message.key, "settings.storage.template.problem.folderEnding")
  }

  func testTheTemplateFieldFollowsTheChosenStorage() async throws {
    let subject = makeSubject(active: StorageProviderID(rawValue: "cloud"), cloudSignedIn: true)
    subject.storage.setFolderTemplate(try FolderTemplate.parse("Telefon/{YYYY}").get(), for: subject.phone.id)
    XCTAssertEqual(subject.viewModel.templateDraft, "Účtenky/{YYYY}/{MM}")

    await subject.viewModel.choose(subject.phone.id)

    XCTAssertEqual(subject.viewModel.templateDraft, "Telefon/{YYYY}")
  }

  func testChoosingAProviderThatNeedsSignInSignsIn() async {
    let subject = makeSubject()

    await subject.viewModel.choose(subject.cloud.id)

    XCTAssertEqual(subject.storage.active?.id, subject.cloud.id)
    XCTAssertEqual(subject.cloud.signIns, 1)
    XCTAssertTrue(subject.cloud.isReady)
    XCTAssertFalse(subject.viewModel.signInProblem)
  }

  func testChoosingTheLocalFolderNeedsNoAccount() async {
    let subject = makeSubject()

    await subject.viewModel.choose(subject.phone.id)

    XCTAssertEqual(subject.storage.active?.id, subject.phone.id)
    XCTAssertEqual(subject.cloud.signIns, 0)
  }

  func testASignInThatDoesNotWorkOutSaysSo() async {
    let subject = makeSubject()
    subject.cloud.failsToSignIn = true

    await subject.viewModel.choose(subject.cloud.id)

    XCTAssertTrue(subject.viewModel.signInProblem)
    XCTAssertFalse(subject.cloud.isReady)
  }

  func testSigningOutLeavesTheProviderChosenButNotReady() async {
    let subject = makeSubject(active: StorageProviderID(rawValue: "cloud"), cloudSignedIn: true)

    await subject.viewModel.signOut(subject.cloud.id)

    XCTAssertEqual(subject.cloud.signOuts, 1)
    XCTAssertEqual(subject.storage.active?.id, subject.cloud.id)
    XCTAssertEqual(subject.viewModel.accounts.map(\.isSignedIn), [false])
  }
}
