import XCTest
@testable import DatoReceipt

/// The folder template per storage (#21): tokens, literal segments, validation.
final class FolderTemplateTests: XCTestCase {
  private func template(_ text: String) throws -> FolderTemplate {
    try FolderTemplate.parse(text).get()
  }

  func testTheStandardTemplateIsReceiptsYearMonth() {
    XCTAssertEqual(FolderTemplate.standard.text, "Účtenky/{YYYY}/{MM}")
    XCTAssertEqual(FolderTemplate.standard.folders(year: 2026, month: 12), ["Účtenky", "2026", "12"])
    XCTAssertEqual(FolderTemplate.standard.folders(year: 2027, month: 1), ["Účtenky", "2027", "01"])
  }

  func testTheOperatorsTemplate() throws {
    let accounting = try template("Accounting/{YYYY}/invoices/{MM}/accepted")

    XCTAssertEqual(accounting.folders(year: 2026, month: 12), ["Accounting", "2026", "invoices", "12", "accepted"])
  }

  func testTheMonthWithoutALeadingZero() throws {
    XCTAssertEqual(try template("Doklady/{YYYY}-{M}").folders(year: 2027, month: 3), ["Doklady", "2027-3"])
  }

  func testAFlatFolderAndDiacriticsAreKeptAsTyped() throws {
    XCTAssertEqual(try template("Účtenky firmy").folders(year: 2026, month: 12), ["Účtenky firmy"])
  }

  func testSurroundingSpacesAreIgnored() throws {
    XCTAssertEqual(try template("  Účtenky/{YYYY}  ").text, "Účtenky/{YYYY}")
  }

  func testAnEmptyTemplateIsRefused() {
    XCTAssertEqual(FolderTemplate.parse(""), .failure(.empty))
    XCTAssertEqual(FolderTemplate.parse("   "), .failure(.empty))
  }

  func testAFolderAboveIsRefused() {
    XCTAssertEqual(FolderTemplate.parse("Účtenky/../{YYYY}"), .failure(.parentFolder))
    XCTAssertEqual(FolderTemplate.parse(".."), .failure(.parentFolder))
  }

  func testALeadingSlashIsRefused() {
    XCTAssertEqual(FolderTemplate.parse("/Účtenky/{YYYY}"), .failure(.leadingSlash))
  }

  func testAnEmptySegmentIsRefused() {
    XCTAssertEqual(FolderTemplate.parse("Účtenky//{YYYY}"), .failure(.emptySegment))
    XCTAssertEqual(FolderTemplate.parse("Účtenky/{YYYY}/"), .failure(.emptySegment))
    XCTAssertEqual(FolderTemplate.parse("Účtenky/ /{YYYY}"), .failure(.emptySegment))
  }

  func testTheFileNameBuilderExpandsATemplateInThePhonesTimeZone() throws {
    let lateOnNewYearsEve = TestData.date(2026, 12, 31, 23, 30)

    XCTAssertEqual(
      TestData.fileNaming.folder(for: lateOnNewYearsEve, template: try template("Accounting/{YYYY}/invoices/{MM}/accepted")),
      ["Accounting", "2026", "invoices", "12", "accepted"]
    )
  }
}
