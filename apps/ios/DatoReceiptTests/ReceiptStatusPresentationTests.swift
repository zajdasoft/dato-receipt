import XCTest
@testable import DatoReceipt

final class ReceiptStatusPresentationTests: XCTestCase {
  func testEveryStatusMapsToItsCzechLabel() {
    let expected: [ReceiptStatus: String] = [
      .reading: "Čte se…",
      .needsReview: "Zkontroluj",
      .storedOnPhone: "Čeká na signál · papír si nech",
      .uploaded: "Nahráno",
    ]

    for status in ReceiptStatus.allCases {
      XCTAssertEqual(LocalizationCatalog.text(forKey: status.label.key, language: "cs"), expected[status], "\(status)")
    }
  }

  func testEveryStatusMapsToItsTone() {
    XCTAssertEqual(ReceiptStatus.reading.tone, .inProgress)
    XCTAssertEqual(ReceiptStatus.needsReview.tone, .attention)
    XCTAssertEqual(ReceiptStatus.storedOnPhone.tone, .attention)
    XCTAssertEqual(ReceiptStatus.uploaded.tone, .success)
  }

  func testOnlyAReceiptWaitingForUploadAsksToKeepThePaper() {
    for status in ReceiptStatus.allCases where status != .storedOnPhone {
      let label = LocalizationCatalog.text(forKey: status.label.key, language: "cs") ?? ""
      XCTAssertFalse(label.contains("papír"), "\(status)")
    }
    XCTAssertFalse((LocalizationCatalog.text(forKey: ReceiptStatus.uploaded.label.key, language: "cs") ?? "").contains("vyhodit"))
  }
}
