import XCTest
@testable import DatoReceipt

@MainActor
final class DoneViewModelTests: XCTestCase {
  private struct Subject {
    let viewModel: DoneViewModel
    let fixture: LibraryFixture
    let navigation: RecordingNavigation
  }

  private func makeSubject(_ outcome: UploadOutcome, signedOut: Bool = false) -> Subject {
    let receipt = TestData.receipt(uploadState: outcome == .pending ? .waitingForUpload : .uploaded)
    let fixture = LibraryFixture(receipts: [receipt])
    if signedOut {
      fixture.provider.capabilities = [.needsSignIn, .confirmsStorage, .deletes]
      fixture.provider.isReady = false
      fixture.provider.account = nil
    }
    let navigation = RecordingNavigation()
    let viewModel = DoneViewModel(
      saved: SavedReceipt(receipt: receipt, outcome: outcome),
      library: fixture.library,
      storageChoice: StorageChoiceViewModel(storage: fixture.storage, fileNaming: TestData.fileNaming),
      navigation: navigation
    )
    return Subject(viewModel: viewModel, fixture: fixture, navigation: navigation)
  }

  func testStoredRemotelyItSaysWhereItIsStored() {
    let viewModel = makeSubject(.stored).viewModel

    XCTAssertTrue(viewModel.isStored)
    XCTAssertEqual(viewModel.title.key, "done.storedTo.title %@")
    XCTAssertEqual(viewModel.message.key, "done.stored.message")
  }

  func testWaitingForUploadItSaysItIsOnThePhone() {
    let viewModel = makeSubject(.pending).viewModel

    XCTAssertFalse(viewModel.isStored)
    XCTAssertFalse(viewModel.waitsForSignIn)
    XCTAssertEqual(viewModel.title.key, "done.waiting.title")
    XCTAssertEqual(viewModel.message.key, "done.waiting.message")
  }

  func testWhenTheProviderCannotTellItIsNotStored() {
    let viewModel = makeSubject(.unconfirmed).viewModel

    XCTAssertFalse(viewModel.isStored)
    XCTAssertEqual(viewModel.title.key, "done.unconfirmed.title")
    XCTAssertEqual(viewModel.message.key, "done.unconfirmed.message")
  }

  func testTheMessageTurnsOnceTheUploadIsConfirmed() async {
    let subject = makeSubject(.pending)
    let file = TestData.receipt().remoteFile
    subject.fixture.provider.statuses[file] = .pending

    await subject.viewModel.refreshOutcome()
    XCTAssertFalse(subject.viewModel.isStored)

    subject.fixture.provider.statuses[file] = .stored
    await subject.viewModel.refreshOutcome()
    XCTAssertTrue(subject.viewModel.isStored)
  }

  /// Acceptance 12: signed out is not "no signal": its own text, and Přihlásit.
  func testSignedOutItSaysSoAndOffersSignIn() async {
    let subject = makeSubject(.pending, signedOut: true)

    XCTAssertTrue(subject.viewModel.waitsForSignIn)
    XCTAssertEqual(subject.viewModel.title.key, "done.waiting.title")
    XCTAssertEqual(subject.viewModel.message.key, "done.signedOut.message %@")

    subject.fixture.provider.statuses[TestData.receipt().remoteFile] = .stored
    await subject.viewModel.signIn()

    XCTAssertEqual(subject.fixture.provider.signIns, 1)
    XCTAssertFalse(subject.viewModel.waitsForSignIn)
    XCTAssertTrue(subject.viewModel.isStored)
  }

  /// Acceptance 11: no text of Uloženo mentions the paper, in any state, cs and en.
  func testNoTextOfTheSavedScreenMentionsThePaper() {
    let subjects = [
      makeSubject(.stored), makeSubject(.pending), makeSubject(.unconfirmed), makeSubject(.pending, signedOut: true),
    ]
    for language in ["cs", "en"] {
      for subject in subjects {
        let viewModel = subject.viewModel
        let texts = [viewModel.title.key, viewModel.message.key]
          .compactMap { LocalizationCatalog.text(forKey: $0, language: language) }
        XCTAssertEqual(texts.count, 2, "\(language): \(viewModel.title.key) \(viewModel.message.key)")
        for text in texts {
          XCTAssertFalse(text.lowercased().contains("papír"), "\(language): \(text)")
          XCTAssertFalse(text.lowercased().contains("paper"), "\(language): \(text)")
        }
      }
    }
  }

  func testTheCardShowsTheDescriptionAndTheFolder() {
    let viewModel = makeSubject(.stored).viewModel

    XCTAssertEqual(viewModel.purchaseDescription, "Lana a karabiny na zakázku Novák")
    XCTAssertEqual(viewModel.location.key, "remote.folder %@")
  }

  func testTheButtonsLeadToANewScanOrBackToTheList() async {
    let subject = makeSubject(.stored)

    XCTAssertEqual(subject.viewModel.captureAnotherTitle.key, "done.scanAnother")
    await subject.viewModel.captureAnother()
    subject.viewModel.backToReceipts()

    XCTAssertEqual(subject.navigation.calls, [.startOver(.scan(.newReceipt)), .backToReceipts])
  }
}
