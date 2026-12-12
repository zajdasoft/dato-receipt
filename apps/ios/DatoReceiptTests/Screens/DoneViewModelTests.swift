import XCTest
@testable import DatoReceipt

@MainActor
final class DoneViewModelTests: XCTestCase {
  private struct Subject {
    let viewModel: DoneViewModel
    let fixture: LibraryFixture
    let scanner: FakeScanner
    let camera: FakeCamera
    let navigation: RecordingNavigation
  }

  private func makeSubject(_ outcome: UploadOutcome) -> Subject {
    let receipt = TestData.receipt()
    let fixture = LibraryFixture(receipts: [receipt])
    let scanner = FakeScanner()
    let camera = FakeCamera()
    let navigation = RecordingNavigation()
    let viewModel = DoneViewModel(
      saved: SavedReceipt(receipt: receipt, outcome: outcome),
      library: fixture.library,
      scanner: scanner,
      camera: camera,
      navigation: navigation
    )
    return Subject(viewModel: viewModel, fixture: fixture, scanner: scanner, camera: camera, navigation: navigation)
  }

  func testStoredRemotelyTheUserMayThrowThePaperAway() {
    let viewModel = makeSubject(.stored).viewModel

    XCTAssertTrue(viewModel.paperCanBeThrownAway)
    XCTAssertEqual(viewModel.title.key, "done.stored.title")
    XCTAssertEqual(viewModel.message.key, "done.stored.message")
  }

  func testWaitingForUploadTheUserKeepsThePaper() {
    let viewModel = makeSubject(.pending).viewModel

    XCTAssertFalse(viewModel.paperCanBeThrownAway)
    XCTAssertEqual(viewModel.title.key, "done.waiting.title")
    XCTAssertEqual(viewModel.message.key, "done.waiting.message")
  }

  func testWhenTheProviderCannotTellTheUserKeepsThePaper() {
    let viewModel = makeSubject(.unconfirmed).viewModel

    XCTAssertFalse(viewModel.paperCanBeThrownAway)
    XCTAssertEqual(viewModel.title.key, "done.unconfirmed.title")
    XCTAssertEqual(viewModel.message.key, "done.unconfirmed.message")
  }

  func testTheMessageTurnsOnceTheUploadIsConfirmed() async {
    let subject = makeSubject(.pending)
    let file = TestData.receipt().remoteFile
    subject.fixture.remoteStore.statuses[file] = .pending

    await subject.viewModel.refreshOutcome()
    XCTAssertFalse(subject.viewModel.paperCanBeThrownAway)

    subject.fixture.remoteStore.statuses[file] = .stored
    await subject.viewModel.refreshOutcome()
    XCTAssertTrue(subject.viewModel.paperCanBeThrownAway)
  }

  func testOnlyTheStoredTextsSayThePaperCanGo() {
    for language in ["cs", "en"] {
      let throwAway = language == "cs" ? "Papír můžeš vyhodit" : "throw the paper away"
      let keep = language == "cs" ? "Papír si zatím nech" : "Keep the paper for now"
      for outcome in [UploadOutcome.stored, .pending, .unconfirmed] {
        let viewModel = makeSubject(outcome).viewModel
        let text = [viewModel.title.key, viewModel.message.key]
          .compactMap { LocalizationCatalog.text(forKey: $0, language: language) }
          .joined(separator: " ")
        XCTAssertEqual(text.contains(throwAway), outcome == .stored, "\(language) \(outcome): \(text)")
        XCTAssertEqual(text.contains(keep), outcome != .stored, "\(language) \(outcome): \(text)")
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

  func testWithoutAScannerTheNextReceiptIsAPhoto() async {
    let subject = makeSubject(.stored)
    subject.scanner.connection = .notYetSupported
    let photo = TestData.photo()
    subject.camera.result = .success(photo)

    XCTAssertEqual(subject.viewModel.captureAnotherTitle.key, "done.photographAnother")
    await subject.viewModel.captureAnother()

    XCTAssertEqual(subject.navigation.calls, [.startOver(.review(photo, .newReceipt))])
  }
}
