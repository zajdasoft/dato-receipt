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
      viewModel: StorageChoiceViewModel(storage: storage, fileNaming: TestData.fileNaming),
      storage: storage,
      cloud: cloud,
      phone: phone
    )
  }

  func testEveryRegisteredProviderIsOffered() {
    let subject = makeSubject()

    XCTAssertEqual(subject.viewModel.options.map(\.id), [subject.cloud.id, subject.phone.id])
    XCTAssertEqual(subject.viewModel.options.map(\.action), [.choose, .choose])
    XCTAssertFalse(subject.viewModel.options.contains { $0.isActive })
    XCTAssertNil(subject.viewModel.activeLocation)
  }

  func testTheActiveProviderOffersSignInOrSignOut() {
    let signedOut = makeSubject(active: StorageProviderID(rawValue: "cloud"))
    XCTAssertEqual(signedOut.viewModel.options.map(\.action), [.signIn, .choose])

    let signedIn = makeSubject(active: StorageProviderID(rawValue: "cloud"), cloudSignedIn: true)
    XCTAssertEqual(signedIn.viewModel.options.map(\.action), [.signOut, .choose])
    XCTAssertEqual(signedIn.viewModel.options.first?.isActive, true)
    XCTAssertEqual(signedIn.viewModel.activeLocation?.key, "settings.storage.location %@")

    let phone = makeSubject(active: StorageProviderID(rawValue: "phone"))
    XCTAssertEqual(phone.viewModel.options.map(\.action), [.choose, .inUse])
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
    XCTAssertEqual(subject.viewModel.options.first?.action, .signIn)
  }
}
