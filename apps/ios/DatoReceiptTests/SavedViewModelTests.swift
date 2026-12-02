import XCTest
@testable import DatoReceipt

final class SavedViewModelTests: XCTestCase {
  private let receipt = TestReceipts.summary(id: "test-receipt", status: .storedOnPhone)

  func testOfflineSaveTellsTheUserToKeepThePaper() {
    let viewModel = SavedViewModel(saved: SavedReceipt(receipt: receipt, outcome: .storedOnPhoneOnly))

    XCTAssertEqual(LocalizationCatalog.text(forKey: viewModel.title.key, language: "cs"), "Uloženo v telefonu.")
    XCTAssertEqual(LocalizationCatalog.text(forKey: viewModel.message.key, language: "cs"), "Nahraju, až bude signál. Papír si zatím nech.")
    XCTAssertEqual(viewModel.messageTone, .attention)
  }

  func testOfflineSaveNeverSaysThePaperCanBeThrownAway() {
    let viewModel = SavedViewModel(saved: SavedReceipt(receipt: receipt, outcome: .storedOnPhoneOnly))

    XCTAssertFalse((LocalizationCatalog.text(forKey: viewModel.title.key, language: "cs") ?? "").contains("vyhodit"))
    XCTAssertFalse((LocalizationCatalog.text(forKey: viewModel.message.key, language: "cs") ?? "").contains("vyhodit"))
  }

  func testUploadedSaveSaysThePaperCanBeThrownAway() {
    let viewModel = SavedViewModel(saved: SavedReceipt(receipt: receipt, outcome: .storedAndUploaded))

    XCTAssertEqual(LocalizationCatalog.text(forKey: viewModel.title.key, language: "cs"), "Uloženo.\nPapír můžeš vyhodit.")
    XCTAssertEqual(LocalizationCatalog.text(forKey: viewModel.message.key, language: "cs"), "Sken i ISDOC jsou v telefonu a na OneDrive.")
    XCTAssertEqual(viewModel.messageTone, .secondary)
  }
}
