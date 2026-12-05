import XCTest
@testable import DatoReceipt

@MainActor
final class AppCoordinatorTests: XCTestCase {
  func testTheScanFlowReplacesTheScanScreenAndStartsOverAfterSaving() {
    let coordinator = AppCoordinator()
    let page = TestData.scan()
    let saved = SavedReceipt(receipt: TestData.receipt(), outcome: .stored)

    coordinator.show(.scan(.newReceipt))
    coordinator.replaceCurrent(with: .review(page, .newReceipt))
    coordinator.show(.describe(.newReceipt(page)))
    XCTAssertEqual(coordinator.path, [.review(page, .newReceipt), .describe(.newReceipt(page))])

    coordinator.goBack()
    XCTAssertEqual(coordinator.path, [.review(page, .newReceipt)])

    coordinator.startOver(with: .done(saved))
    XCTAssertEqual(coordinator.path, [.done(saved)])

    coordinator.backToReceipts()
    XCTAssertEqual(coordinator.path, [])
  }

  func testReplacingOrGoingBackOnTheListIsSafe() {
    let coordinator = AppCoordinator()

    coordinator.goBack()
    coordinator.replaceCurrent(with: .settings)

    XCTAssertEqual(coordinator.path, [.settings])
  }
}
