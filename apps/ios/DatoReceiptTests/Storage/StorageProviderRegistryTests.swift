import XCTest
@testable import DatoReceipt

@MainActor
final class StorageProviderRegistryTests: XCTestCase {
  private func makeProviders() -> (oneDrive: FakeStorageProvider, local: FakeStorageProvider) {
    (
      FakeStorageProvider(id: .oneDrive, capabilities: [.needsSignIn, .confirmsStorage, .deletes]),
      FakeStorageProvider(id: .onThisPhone, capabilities: [.deletes])
    )
  }

  private func makeDefaults() -> UserDefaults {
    UserDefaults(suiteName: "StorageProviderRegistryTests-\(UUID().uuidString)") ?? .standard
  }

  func testNothingIsChosenAtFirst() {
    let (oneDrive, local) = makeProviders()
    let registry = StorageProviderRegistry(providers: [oneDrive, local], defaults: makeDefaults())

    XCTAssertNil(registry.active)
    XCTAssertEqual(registry.providers.map(\.id), [.oneDrive, .onThisPhone])
  }

  func testTheChoiceIsRememberedAcrossLaunches() {
    let (oneDrive, local) = makeProviders()
    let defaults = makeDefaults()
    StorageProviderRegistry(providers: [oneDrive, local], defaults: defaults).choose(.onThisPhone)

    let reopened = StorageProviderRegistry(providers: [oneDrive, local], defaults: defaults)

    XCTAssertEqual(reopened.active?.id, .onThisPhone)
    XCTAssertTrue(reopened.provider(id: .oneDrive) === oneDrive)
  }

  func testARememberedProviderThatIsGoneIsNotChosen() {
    let (oneDrive, local) = makeProviders()
    let defaults = makeDefaults()
    StorageProviderRegistry(providers: [oneDrive, local], defaults: defaults).choose(.oneDrive)

    let reopened = StorageProviderRegistry(providers: [local], defaults: defaults)

    XCTAssertNil(reopened.active)
    XCTAssertNil(reopened.provider(id: .oneDrive))
  }

  func testWithoutMemoryTheInitialChoiceHolds() {
    let (oneDrive, local) = makeProviders()
    let registry = StorageProviderRegistry(providers: [oneDrive, local], defaults: nil, initial: .oneDrive)

    XCTAssertEqual(registry.active?.id, .oneDrive)
    registry.choose(.onThisPhone)
    XCTAssertEqual(registry.active?.id, .onThisPhone)
  }

  func testEveryProviderStartsWithTheStandardFolderTemplate() {
    let (oneDrive, local) = makeProviders()
    let registry = StorageProviderRegistry(providers: [oneDrive, local], defaults: makeDefaults())

    XCTAssertEqual(registry.folderTemplate(for: .oneDrive), .standard)
    XCTAssertEqual(registry.folderTemplate(for: .onThisPhone), .standard)
  }

  func testTheFolderTemplateIsPerProviderAndRememberedAcrossLaunches() throws {
    let (oneDrive, local) = makeProviders()
    let defaults = makeDefaults()
    let accounting = try FolderTemplate.parse("Accounting/{YYYY}/invoices/{MM}/accepted").get()
    StorageProviderRegistry(providers: [oneDrive, local], defaults: defaults).setFolderTemplate(accounting, for: .oneDrive)

    let reopened = StorageProviderRegistry(providers: [oneDrive, local], defaults: defaults)

    XCTAssertEqual(reopened.folderTemplate(for: .oneDrive), accounting)
    XCTAssertEqual(reopened.folderTemplate(for: .onThisPhone), .standard)
  }

  func testARememberedTemplateThatIsNoLongerValidFallsBackToTheStandard() {
    let (oneDrive, local) = makeProviders()
    let defaults = makeDefaults()
    defaults.set("/../x", forKey: StorageProviderRegistry.folderTemplateKey(for: .oneDrive))

    let registry = StorageProviderRegistry(providers: [oneDrive, local], defaults: defaults)

    XCTAssertEqual(registry.folderTemplate(for: .oneDrive), .standard)
  }

  func testAnUnknownChoiceChangesNothing() {
    let (oneDrive, _) = makeProviders()
    let registry = StorageProviderRegistry(providers: [oneDrive], defaults: nil, initial: .oneDrive)

    registry.choose(StorageProviderID(rawValue: "dropbox"))

    XCTAssertEqual(registry.active?.id, .oneDrive)
  }
}
