import XCTest
@testable import DatoReceipt

@MainActor
final class DoneViewModelTests: XCTestCase {
  private func makeViewModel(_ outcome: UploadOutcome) -> (DoneViewModel, RecordingNavigation) {
    let navigation = RecordingNavigation()
    let saved = SavedReceipt(receipt: TestData.receipt(), outcome: outcome)
    return (DoneViewModel(saved: saved, navigation: navigation), navigation)
  }

  func testStoredRemotelyTheUserMayThrowThePaperAway() {
    let (viewModel, _) = makeViewModel(.stored)

    XCTAssertTrue(viewModel.paperCanBeThrownAway)
    XCTAssertEqual(viewModel.title.key, "done.stored.title")
    XCTAssertEqual(viewModel.message.key, "done.stored.message")
  }

  func testWaitingForUploadTheUserKeepsThePaper() {
    let (viewModel, _) = makeViewModel(.waitingForConnection)

    XCTAssertFalse(viewModel.paperCanBeThrownAway)
    XCTAssertEqual(viewModel.title.key, "done.waiting.title")
    XCTAssertEqual(viewModel.message.key, "done.waiting.message")
  }

  func testOnlyTheStoredTextsSayThePaperCanGo() {
    for language in ["cs", "en"] {
      let stored = makeViewModel(.stored).0
      let waiting = makeViewModel(.waitingForConnection).0
      let storedText = [stored.title.key, stored.message.key]
        .compactMap { LocalizationCatalog.text(forKey: $0, language: language) }
        .joined(separator: " ")
      let waitingText = [waiting.title.key, waiting.message.key]
        .compactMap { LocalizationCatalog.text(forKey: $0, language: language) }
        .joined(separator: " ")
      let throwAway = language == "cs" ? "Papír můžeš vyhodit" : "throw the paper away"
      let keep = language == "cs" ? "Papír si zatím nech" : "Keep the paper for now"

      XCTAssertTrue(storedText.contains(throwAway), "\(language): \(storedText)")
      XCTAssertFalse(waitingText.contains(throwAway), "\(language): \(waitingText)")
      XCTAssertTrue(waitingText.contains(keep), "\(language): \(waitingText)")
    }
  }

  func testTheCardShowsTheDescriptionAndTheFolder() {
    let (viewModel, _) = makeViewModel(.stored)

    XCTAssertEqual(viewModel.purchaseDescription, "Lana a karabiny na zakázku Novák")
    XCTAssertEqual(viewModel.location.key, "remote.folder %@")
  }

  func testTheButtonsLeadToANewScanOrBackToTheList() {
    let (viewModel, navigation) = makeViewModel(.stored)

    viewModel.scanAnother()
    viewModel.backToReceipts()

    XCTAssertEqual(navigation.calls, [.startOver(.scan(.newReceipt)), .backToReceipts])
  }
}
