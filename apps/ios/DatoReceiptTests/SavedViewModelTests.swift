import XCTest
@testable import DatoReceipt

final class SavedViewModelTests: XCTestCase {
  private let receipt = TestReceipts.summary(id: "test-receipt", status: .storedOnPhone)

  func testOfflineSaveTellsTheUserToKeepThePaper() {
    let viewModel = SavedViewModel(saved: SavedReceipt(receipt: receipt, outcome: .storedOnPhoneOnly))

    XCTAssertEqual(CzechCatalog.text(forKey: viewModel.title.key), "Uloženo v telefonu.")
    XCTAssertEqual(CzechCatalog.text(forKey: viewModel.message.key), "Nahraju, až bude signál. Papír si zatím nech.")
    XCTAssertEqual(viewModel.messageTone, .attention)
  }

  func testOfflineSaveNeverSaysThePaperCanBeThrownAway() {
    let viewModel = SavedViewModel(saved: SavedReceipt(receipt: receipt, outcome: .storedOnPhoneOnly))

    XCTAssertFalse((CzechCatalog.text(forKey: viewModel.title.key) ?? "").contains("vyhodit"))
    XCTAssertFalse((CzechCatalog.text(forKey: viewModel.message.key) ?? "").contains("vyhodit"))
  }

  func testUploadedSaveSaysThePaperCanBeThrownAway() {
    let viewModel = SavedViewModel(saved: SavedReceipt(receipt: receipt, outcome: .storedAndUploaded))

    XCTAssertEqual(CzechCatalog.text(forKey: viewModel.title.key), "Uloženo.\nPapír můžeš vyhodit.")
    XCTAssertEqual(CzechCatalog.text(forKey: viewModel.message.key), "Sken i ISDOC jsou v telefonu a na OneDrive.")
    XCTAssertEqual(viewModel.messageTone, .secondary)
  }
}
