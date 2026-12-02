import XCTest
@testable import DatoReceipt

@MainActor
final class ReceiptListViewModelTests: XCTestCase {
  func testReceiptsAreSplitIntoToReviewAndDone() async {
    let provider = FakeReceiptDataProvider(summaries: [
      TestReceipts.summary(id: "reading", status: .reading, merchantName: nil),
      TestReceipts.summary(id: "review", status: .needsReview),
      TestReceipts.summary(id: "phone", status: .storedOnPhone),
      TestReceipts.summary(id: "uploaded", status: .uploaded),
    ])
    let viewModel = ReceiptListViewModel(provider: provider)
    await viewModel.load()

    XCTAssertEqual(viewModel.toReview.map(\.id), ["reading", "review"])
    XCTAssertEqual(viewModel.done.map(\.id), ["phone", "uploaded"])
  }

  func testRowsOpenTheScreenTheirStatusNeeds() async {
    let provider = FakeReceiptDataProvider(summaries: [
      TestReceipts.summary(id: "reading", status: .reading, merchantName: nil),
      TestReceipts.summary(id: "review", status: .needsReview),
      TestReceipts.summary(id: "uploaded", status: .uploaded),
    ])
    let viewModel = ReceiptListViewModel(provider: provider)
    await viewModel.load()

    XCTAssertEqual(viewModel.toReview.map(\.openAction), [.reading, .verification(receiptId: "review")])
    XCTAssertEqual(viewModel.done.map(\.openAction), [nil])
  }

  func testToReviewHeadingCountsTheReceipts() async {
    let provider = FakeReceiptDataProvider(summaries: [
      TestReceipts.summary(id: "a", status: .needsReview),
      TestReceipts.summary(id: "b", status: .needsReview),
    ])
    let viewModel = ReceiptListViewModel(provider: provider)
    await viewModel.load()

    XCTAssertEqual(viewModel.toReviewHeading.key, "receipts.section.toReview %lld")
    XCTAssertEqual(LocalizationCatalog.text(forKey: viewModel.toReviewHeading.key, language: "cs"), "Ke kontrole · %lld")
  }

  func testScannerChipNamesTheReadyScanner() async {
    let viewModel = ReceiptListViewModel(provider: FakeReceiptDataProvider())
    await viewModel.load()

    XCTAssertEqual(viewModel.scannerChipText?.key, "receipts.scannerChip.ready %@")
  }
}
