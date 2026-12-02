import XCTest
@testable import DatoReceipt

@MainActor
final class VerificationViewModelTests: XCTestCase {
  func testConfirmIsDisabledUntilEveryDoubtfulFieldIsReviewed() async {
    let provider = FakeReceiptDataProvider(detail: TestReceipts.detail(doubtfulLineItemIds: [1, 3]))
    let viewModel = VerificationViewModel(receiptId: "test-receipt", provider: provider)
    await viewModel.load()

    XCTAssertFalse(viewModel.canConfirm)
    XCTAssertEqual(viewModel.pendingDoubtfulFields.count, 2)

    viewModel.markReviewed(.lineItem(1))
    XCTAssertFalse(viewModel.canConfirm)
    XCTAssertEqual(viewModel.pendingDoubtfulFields.count, 1)

    viewModel.markReviewed(.lineItem(3))
    XCTAssertTrue(viewModel.canConfirm)
    XCTAssertTrue(viewModel.pendingDoubtfulFields.isEmpty)
  }

  func testReviewingAFieldThatIsNotDoubtfulDoesNotEnableConfirm() async {
    let provider = FakeReceiptDataProvider(detail: TestReceipts.detail(doubtfulLineItemIds: [2]))
    let viewModel = VerificationViewModel(receiptId: "test-receipt", provider: provider)
    await viewModel.load()

    viewModel.markReviewed(.lineItem(1))
    viewModel.markReviewed(.total)

    XCTAssertFalse(viewModel.canConfirm)
  }

  func testConfirmIsDisabledBeforeTheReceiptIsLoaded() {
    let provider = FakeReceiptDataProvider(detail: TestReceipts.detail(doubtfulLineItemIds: []))
    let viewModel = VerificationViewModel(receiptId: "test-receipt", provider: provider)

    XCTAssertFalse(viewModel.canConfirm)
  }

  func testConfirmingPastAnUnreviewedDoubtfulFieldSavesNothing() async {
    let provider = FakeReceiptDataProvider(detail: TestReceipts.detail(doubtfulLineItemIds: [2]))
    let viewModel = VerificationViewModel(receiptId: "test-receipt", provider: provider)
    await viewModel.load()

    let saved = await viewModel.confirm()

    XCTAssertNil(saved)
    let confirmations = await provider.confirmations
    XCTAssertTrue(confirmations.isEmpty)
  }

  func testConfirmAfterReviewRecordsTheReviewedFieldsAndReturnsTheOutcome() async {
    let provider = FakeReceiptDataProvider(
      detail: TestReceipts.detail(doubtfulLineItemIds: [2]),
      outcome: .storedOnPhoneOnly
    )
    let viewModel = VerificationViewModel(receiptId: "test-receipt", provider: provider)
    await viewModel.load()
    viewModel.markReviewed(.lineItem(2))

    let saved = await viewModel.confirm()

    XCTAssertEqual(saved?.outcome, .storedOnPhoneOnly)
    XCTAssertEqual(saved?.receipt.id, "test-receipt")
    XCTAssertEqual(saved?.receipt.merchantName, "Test Merchant")
    let confirmations = await provider.confirmations
    XCTAssertEqual(confirmations.map(\.receiptId), ["test-receipt"])
    XCTAssertEqual(confirmations.first?.reviewedFields, [.lineItem(2)])
  }

  func testConfirmationRecordsWhoConfirmedAndThatNothingWasEdited() async {
    let provider = FakeReceiptDataProvider(detail: TestReceipts.detail(doubtfulLineItemIds: [2]))
    let viewModel = VerificationViewModel(receiptId: "test-receipt", provider: provider)
    await viewModel.load()
    viewModel.markReviewed(.lineItem(2))

    _ = await viewModel.confirm()

    let confirmation = await provider.confirmations.first
    XCTAssertEqual(confirmation?.confirmedBy, .deviceUser)
    XCTAssertEqual(confirmation?.editedFields, [])
    XCTAssertEqual(confirmation?.reviewedFields, [.lineItem(2)])
  }

  func testConfirmationRecordsWhichFieldsWereEdited() async {
    let provider = FakeReceiptDataProvider(detail: TestReceipts.detail(doubtfulLineItemIds: [2]))
    let viewModel = VerificationViewModel(receiptId: "test-receipt", provider: provider)
    await viewModel.load()

    viewModel.recordEdit(of: .lineItem(2))
    viewModel.recordEdit(of: .date)
    XCTAssertTrue(viewModel.canConfirm)

    _ = await viewModel.confirm()

    let confirmation = await provider.confirmations.first
    XCTAssertEqual(confirmation?.confirmedBy, .deviceUser)
    XCTAssertEqual(confirmation?.editedFields, [.lineItem(2), .date])
    XCTAssertEqual(confirmation?.reviewedFields, [.lineItem(2)])
  }

  func testDoubtfulFieldIsHighlightedOnlyUntilReviewed() async {
    let provider = FakeReceiptDataProvider(detail: TestReceipts.detail(doubtfulLineItemIds: [2]))
    let viewModel = VerificationViewModel(receiptId: "test-receipt", provider: provider)
    await viewModel.load()

    XCTAssertEqual(viewModel.pendingDoubt(for: .lineItem(2))?.reason, .quantityUncertain)
    XCTAssertNil(viewModel.pendingDoubt(for: .lineItem(1)))

    viewModel.markReviewed(.lineItem(2))
    XCTAssertNil(viewModel.pendingDoubt(for: .lineItem(2)))
  }

  func testSampleReceiptCarriesADoubtfulField() async {
    let provider = SampleReceiptDataProvider(connectivity: .online)
    let progress = await provider.readingProgress()
    let viewModel = VerificationViewModel(receiptId: progress.receiptId, provider: provider)
    await viewModel.load()

    XCTAssertNotNil(viewModel.receipt)
    XCTAssertFalse(viewModel.canConfirm)
  }
}
