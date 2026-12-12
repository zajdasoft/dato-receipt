import XCTest
@testable import DatoReceipt

/// The library over the storage strategy: which provider a receipt goes to and
/// stays with, R1 by capability, and the offline queue.
@MainActor
final class ReceiptLibraryStorageTests: XCTestCase {
  func testAReceiptRemembersItsProviderAndTheProvidersReference() async throws {
    let fixture = LibraryFixture()
    fixture.provider.uploadReference = "item-7"

    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(saved.receipt.remoteFile.providerId, fixture.provider.id)
    XCTAssertEqual(saved.receipt.remoteFile.reference, "item-7")
    XCTAssertEqual(fixture.library.receipt(id: saved.receipt.id)?.remoteFile.reference, "item-7")
  }

  /// #21 acceptance 4: the operator's template files a December 2026 receipt under it.
  func testANewReceiptGoesToTheFolderOfItsProvidersTemplate() async throws {
    let fixture = LibraryFixture()
    let accounting = try FolderTemplate.parse("Accounting/{YYYY}/invoices/{MM}/accepted").get()
    fixture.storage.setFolderTemplate(accounting, for: fixture.provider.id)

    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(saved.receipt.remoteFile.folder, ["Accounting", "2026", "invoices", "12", "accepted"])
    XCTAssertEqual(fixture.provider.uploadedFiles.map(\.folder), [["Accounting", "2026", "invoices", "12", "accepted"]])
    XCTAssertEqual(saved.receipt.remoteFile.name, "2026-12-05_18-21_Kava.pdf")
  }

  func testAnotherProvidersTemplateDoesNotApply() async throws {
    let other = FakeStorageProvider(id: StorageProviderID(rawValue: "other"))
    let fixture = LibraryFixture(extraProviders: [other])
    fixture.storage.setFolderTemplate(try FolderTemplate.parse("Jinde/{YYYY}").get(), for: other.id)

    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")

    XCTAssertEqual(saved.receipt.remoteFile.folder, ["Účtenky", "2026", "12"])
  }

  /// R1 by capability: a provider that cannot confirm a copy off the phone never reports it stored.
  func testAProviderThatCannotConfirmNeverReportsStored() async throws {
    let fixture = LibraryFixture()
    fixture.provider.capabilities = [.deletes]
    fixture.provider.uploadOutcome = .stored

    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
    XCTAssertEqual(saved.outcome, .unconfirmed)
    XCTAssertEqual(saved.receipt.uploadState, .unconfirmed)

    let refreshed = await fixture.library.refreshUpload(of: saved.receipt.id)
    XCTAssertEqual(refreshed?.uploadState, .unconfirmed)
  }

  func testWithoutAChosenProviderNothingIsSaved() async {
    let fixture = LibraryFixture(active: nil)

    XCTAssertTrue(fixture.library.needsStorage)
    do {
      _ = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
      XCTFail("saving without a provider should throw")
    } catch {
      XCTAssertEqual(error as? ReceiptLibraryError, .noStorageChosen)
    }
    XCTAssertTrue(fixture.library.receipts.isEmpty)
  }

  func testASignedOutProviderAsksForAChoiceAgain() {
    let fixture = LibraryFixture()
    XCTAssertFalse(fixture.library.needsStorage)

    fixture.provider.isReady = false

    XCTAssertTrue(fixture.library.needsStorage)
  }

  /// Switching providers never loses track of where existing receipts live.
  func testExistingReceiptsStayWithTheirProviderAfterSwitching() async throws {
    let other = FakeStorageProvider(id: StorageProviderID(rawValue: "other"))
    let fixture = LibraryFixture(extraProviders: [other])
    let first = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Lana")

    fixture.storage.choose(other.id)
    let corrected = try await fixture.library.updateDescription(of: first.receipt.id, to: "Lana a karabiny")
    let second = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
    try await fixture.library.delete(id: first.receipt.id)
    await fixture.library.refreshUploads()

    XCTAssertEqual(corrected.receipt.remoteFile.providerId, fixture.provider.id)
    XCTAssertEqual(fixture.provider.uploadedFiles.map(\.name), ["2026-12-05_18-21_Lana.pdf", "2026-12-05_18-21_Lana_a_karabiny.pdf"])
    XCTAssertEqual(fixture.provider.deletedFiles.map(\.name), ["2026-12-05_18-21_Lana.pdf", "2026-12-05_18-21_Lana_a_karabiny.pdf"])
    XCTAssertEqual(second.receipt.remoteFile.providerId, other.id)
    XCTAssertEqual(other.uploadedFiles.map(\.name), ["2026-12-05_18-21_Kava.pdf"])
    XCTAssertTrue(other.deletedFiles.isEmpty)
  }

  /// A receipt saved before providers existed (no provider id) is left where it is.
  func testAReceiptFromBeforeProvidersIsLeftAlone() async throws {
    var receipt = TestData.receipt(uploadState: .unconfirmed)
    receipt.remoteFile.providerId = nil
    let fixture = LibraryFixture(receipts: [receipt])

    await fixture.library.refreshUploads()
    try await fixture.library.delete(id: receipt.id)

    XCTAssertTrue(fixture.provider.calls.isEmpty)
    XCTAssertEqual(fixture.store.deletedIds, [receipt.id])
  }

  func testAnIndexWrittenBeforeProvidersStillReads() throws {
    var receipt = TestData.receipt()
    receipt.remoteFile.providerId = nil
    let encoded = try JSONEncoder().encode(receipt)
    XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("providerId"))

    let decoded = try JSONDecoder().decode(Receipt.self, from: encoded)

    XCTAssertEqual(decoded, receipt)
    XCTAssertNil(decoded.remoteFile.reference)
    XCTAssertNil(decoded.remoteMayHoldOlderVersion)
    XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("remoteMayHoldOlderVersion"))
  }

  func testAProviderThatCannotDeleteIsNotAskedTo() async throws {
    let fixture = LibraryFixture()
    fixture.provider.capabilities = [.confirmsStorage]
    let saved = try await fixture.library.addReceipt(page: TestData.scan(), purchaseDescription: "Lana")

    _ = try await fixture.library.updateDescription(of: saved.receipt.id, to: "Lana a karabiny")
    try await fixture.library.delete(id: saved.receipt.id)

    XCTAssertTrue(fixture.provider.deletedFiles.isEmpty)
    XCTAssertTrue(fixture.library.receipts.isEmpty)
  }

  /// Acceptance 3 over the real OneDrive provider and a fake Microsoft cloud:
  /// an offline save waits, and the next refresh with a connection uploads it.
  func testAnOfflineSaveToOneDriveUploadsByItselfOnceOnline() async throws {
    let cloud = FakeMicrosoftCloud()
    let signIn = MicrosoftSignIn(
      configuration: OneDriveConfiguration(clientId: "client-1", tenant: "common", redirectURI: "msauth.com.zajdasoft.dato.receipt://auth"),
      transport: cloud,
      tokenStore: FakeTokenStore(),
      webSignIn: FakeWebSignIn()
    )
    let oneDrive = OneDriveProvider(signIn: signIn, transport: cloud)
    try await oneDrive.signIn()
    let store = FakeReceiptStore()
    let library = ReceiptLibrary(
      store: store,
      pdfComposer: FakePDFComposer(),
      storage: StorageProviderRegistry(providers: [oneDrive], defaults: nil, initial: .oneDrive),
      fileNaming: TestData.fileNaming
    )

    cloud.online = false
    let saved = try await library.addReceipt(page: TestData.scan(), purchaseDescription: "Kancelářské potřeby")
    XCTAssertEqual(saved.outcome, .pending)
    await library.refreshUploads()
    XCTAssertEqual(library.receipt(id: saved.receipt.id)?.uploadState, .waitingForUpload)

    cloud.online = true
    await library.refreshUploads()

    let receipt = try XCTUnwrap(library.receipt(id: saved.receipt.id))
    XCTAssertEqual(receipt.uploadState, .uploaded)
    XCTAssertNotNil(cloud.files["Účtenky/2026/12/2026-12-05_18-21_Kancelarske_potreby.pdf"])
  }

  /// Acceptance 8 over OneDrive: a correction that keeps the file name
  /// ("Káva" → "Kava") and could not upload is never taken as stored because
  /// Graph still has the previous PDF at that path.
  func testACorrectionKeepingTheNameIsNotStoredOnOneDriveWhileTheOldFileIsThere() async throws {
    let cloud = FakeMicrosoftCloud()
    let signIn = MicrosoftSignIn(
      configuration: OneDriveConfiguration(clientId: "client-1", tenant: "common", redirectURI: "msauth.com.zajdasoft.dato.receipt://auth"),
      transport: cloud,
      tokenStore: FakeTokenStore(),
      webSignIn: FakeWebSignIn()
    )
    let oneDrive = OneDriveProvider(signIn: signIn, transport: cloud)
    try await oneDrive.signIn()
    let library = ReceiptLibrary(
      store: FakeReceiptStore(),
      pdfComposer: FakePDFComposer(),
      storage: StorageProviderRegistry(providers: [oneDrive], defaults: nil, initial: .oneDrive),
      fileNaming: TestData.fileNaming
    )
    let saved = try await library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
    let path = "Účtenky/2026/12/2026-12-05_18-21_Kava.pdf"
    XCTAssertEqual(cloud.files[path]?.data, Data("Káva".utf8))

    cloud.online = false
    let corrected = try await library.updateDescription(of: saved.receipt.id, to: "Kava")
    XCTAssertEqual(corrected.receipt.remoteFile.name, saved.receipt.remoteFile.name)
    XCTAssertEqual(corrected.outcome, .pending)

    cloud.online = true
    cloud.nextUploadStatus = 423
    await library.refreshUploads()
    XCTAssertEqual(library.receipt(id: saved.receipt.id)?.uploadState, .waitingForUpload)
    XCTAssertEqual(cloud.files[path]?.data, Data("Káva".utf8))

    await library.refreshUploads()
    XCTAssertEqual(library.receipt(id: saved.receipt.id)?.uploadState, .uploaded)
    XCTAssertEqual(cloud.files[path]?.data, Data("Kava".utf8))
  }

  /// Round 3 / R1 over OneDrive: a receipt saved offline is not stored on the
  /// strength of a file this phone never uploaded at the same path; it is
  /// uploaded, and stored on that upload's answer.
  func testAnUnknownFileAtTheSamePathIsNotTakenAsThisReceiptStoredOnOneDrive() async throws {
    let cloud = FakeMicrosoftCloud()
    let signIn = MicrosoftSignIn(
      configuration: OneDriveConfiguration(clientId: "client-1", tenant: "common", redirectURI: "msauth.com.zajdasoft.dato.receipt://auth"),
      transport: cloud,
      tokenStore: FakeTokenStore(),
      webSignIn: FakeWebSignIn()
    )
    let oneDrive = OneDriveProvider(signIn: signIn, transport: cloud)
    try await oneDrive.signIn()
    let library = ReceiptLibrary(
      store: FakeReceiptStore(),
      pdfComposer: FakePDFComposer(),
      storage: StorageProviderRegistry(providers: [oneDrive], defaults: nil, initial: .oneDrive),
      fileNaming: TestData.fileNaming
    )
    let path = "Účtenky/2026/12/2026-12-05_18-21_Kava.pdf"

    cloud.online = false
    let saved = try await library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
    XCTAssertEqual(saved.outcome, .pending)
    cloud.store(Data("%PDF-another-phone".utf8), at: path)

    cloud.online = true
    cloud.nextUploadStatus = 423
    await library.refreshUploads()
    XCTAssertEqual(library.receipt(id: saved.receipt.id)?.uploadState, .waitingForUpload)

    await library.refreshUploads()
    let receipt = try XCTUnwrap(library.receipt(id: saved.receipt.id))
    XCTAssertEqual(receipt.uploadState, .uploaded)
    XCTAssertEqual(cloud.files[path]?.data, Data("Káva".utf8))
    XCTAssertEqual(receipt.remoteFile.reference, cloud.files[path]?.id)
  }

  /// Acceptance 10 over OneDrive: signed out, Odstranit removes the receipt from
  /// the phone; the file goes from OneDrive after the next sign-in.
  func testASignedOutDeleteRemovesTheOneDriveFileAfterSigningIn() async throws {
    let cloud = FakeMicrosoftCloud()
    let signIn = MicrosoftSignIn(
      configuration: OneDriveConfiguration(clientId: "client-1", tenant: "common", redirectURI: "msauth.com.zajdasoft.dato.receipt://auth"),
      transport: cloud,
      tokenStore: FakeTokenStore(),
      webSignIn: FakeWebSignIn()
    )
    let oneDrive = OneDriveProvider(signIn: signIn, transport: cloud)
    try await oneDrive.signIn()
    let store = FakeReceiptStore()
    let library = ReceiptLibrary(
      store: store,
      pdfComposer: FakePDFComposer(),
      storage: StorageProviderRegistry(providers: [oneDrive], defaults: nil, initial: .oneDrive),
      fileNaming: TestData.fileNaming
    )
    let saved = try await library.addReceipt(page: TestData.scan(), purchaseDescription: "Káva")
    await oneDrive.signOut()

    try await library.delete(id: saved.receipt.id)
    XCTAssertTrue(library.receipts.isEmpty)
    XCTAssertEqual(cloud.files.count, 1)

    try await oneDrive.signIn()
    await library.refreshUploads()

    XCTAssertTrue(cloud.files.isEmpty)
    XCTAssertTrue(store.pendingRemoteDeletes.isEmpty)
  }

  /// Acceptance 2 over OneDrive: Opravit popis stores the new name before the old one goes.
  func testARenameOnOneDriveRemovesTheOldFileOnlyAfterTheNewOneIsStored() async throws {
    let cloud = FakeMicrosoftCloud()
    let signIn = MicrosoftSignIn(
      configuration: OneDriveConfiguration(clientId: "client-1", tenant: "common", redirectURI: "msauth.com.zajdasoft.dato.receipt://auth"),
      transport: cloud,
      tokenStore: FakeTokenStore(),
      webSignIn: FakeWebSignIn()
    )
    let oneDrive = OneDriveProvider(signIn: signIn, transport: cloud)
    try await oneDrive.signIn()
    let library = ReceiptLibrary(
      store: FakeReceiptStore(),
      pdfComposer: FakePDFComposer(),
      storage: StorageProviderRegistry(providers: [oneDrive], defaults: nil, initial: .oneDrive),
      fileNaming: TestData.fileNaming
    )
    let saved = try await library.addReceipt(page: TestData.scan(), purchaseDescription: "Lana")

    _ = try await library.updateDescription(of: saved.receipt.id, to: "Lana a karabiny")

    XCTAssertEqual(Array(cloud.files.keys), ["Účtenky/2026/12/2026-12-05_18-21_Lana_a_karabiny.pdf"])
    let writes = cloud.graphCalls.filter { $0.hasPrefix("PUT") || $0.hasPrefix("DELETE") }
    XCTAssertEqual(writes.count, 3)
    XCTAssertTrue(writes[1].hasPrefix("PUT") && writes[1].contains("Lana_a_karabiny"), "\(writes)")
    XCTAssertTrue(writes[2].hasPrefix("DELETE"), "\(writes)")
  }
}
