import XCTest
@testable import DatoReceipt

final class ReceiptDateFormatterTests: XCTestCase {
  private let formatter = ReceiptDateFormatter(timeZone: TestData.timeZone, now: { TestData.saturdayEvening })

  func testToday() {
    XCTAssertEqual(formatter.day(of: TestData.date(2026, 12, 5, 0, 1)), .today)
    XCTAssertEqual(formatter.time(of: TestData.date(2026, 12, 5, 7, 5)), "07:05")
  }

  func testYesterday() {
    XCTAssertEqual(formatter.day(of: TestData.date(2026, 12, 4, 23, 59)), .yesterday)
  }

  func testEarlierThisYearIsDayAndMonth() {
    XCTAssertEqual(formatter.day(of: TestData.date(2026, 12, 1, 17, 2)), .date("1. 12."))
    XCTAssertEqual(formatter.text(for: TestData.date(2026, 12, 1, 17, 2)), "1. 12. 17:02")
  }

  func testAnotherYearCarriesTheYear() {
    XCTAssertEqual(formatter.day(of: TestData.date(2025, 12, 12, 9, 0)), .date("12. 12. 2025"))
  }
}
