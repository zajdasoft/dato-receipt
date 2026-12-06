import XCTest
@testable import DatoReceipt

final class ReceiptFileNameBuilderTests: XCTestCase {
  private let builder = ReceiptFileNameBuilder(timeZone: TestData.timeZone)
  private let evening = TestData.saturdayEvening

  private func name(_ purchaseDescription: String, takenNames: Set<String> = []) -> String {
    builder.fileName(purchaseDescription: purchaseDescription, createdAt: evening, takenNames: takenNames)
  }

  func testTheIssueExample() {
    XCTAssertEqual(
      name("Lana a karabiny na zakázku Novák"),
      "2026-12-05_18-21_Lana_a_karabiny_na_zakazku_Novak.pdf"
    )
  }

  func testEveryCzechDiacriticIsRemoved() {
    XCTAssertEqual(
      name("Příliš žluťoučký kůň úpěl ďábelské ódy, ŘEŠENÍ Čtyř Ťuků"),
      "2026-12-05_18-21_Prilis_zlutoucky_kun_upel_dabelske_ody_RESENI_Ctyr_Tuku.pdf"
    )
  }

  func testOtherLettersAreTransliterated() {
    XCTAssertEqual(name("Straße Łódź"), "2026-12-05_18-21_Strasse_Lodz.pdf")
  }

  func testCharactersUnsafeOnAFileSystemSeparateWords() {
    XCTAssertEqual(
      name(#"Faktura: 12/2026 * "nová" <dílna>?|\ .."#),
      "2026-12-05_18-21_Faktura_12_2026_nova_dilna.pdf"
    )
  }

  func testWhitespaceAndPunctuationCollapseIntoOneUnderscore() {
    XCTAssertEqual(name("  Tankování,   cesta\tdo\nBrna  "), "2026-12-05_18-21_Tankovani_cesta_do_Brna.pdf")
  }

  func testTheNameUsesOnlySafeCharacters() {
    let fileName = name("Ž😀 ~ `$%^&()[]{}+=;',.!@# č")
    let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-.")
    XCTAssertTrue(fileName.unicodeScalars.allSatisfy { allowed.contains($0) }, fileName)
    XCTAssertEqual(fileName, "2026-12-05_18-21_Z_c.pdf")
  }

  func testADescriptionWithNothingUsableFallsBack() {
    XCTAssertEqual(name("!!! ???"), "2026-12-05_18-21_uctenka.pdf")
  }

  func testALongDescriptionIsCutAtAWordBoundary() {
    let long = Array(repeating: "karabina", count: 30).joined(separator: " ")
    let fileName = name(long)
    let description = fileName.dropFirst("2026-12-05_18-21_".count).dropLast(".pdf".count)

    XCTAssertLessThanOrEqual(description.count, ReceiptFileNameBuilder.maximumDescriptionLength)
    XCTAssertTrue(description.hasSuffix("karabina"), String(description))
    XCTAssertFalse(description.hasSuffix("_"))
    XCTAssertEqual(description.count, 9 * 8 + 8)
  }

  func testASingleOverlongWordIsCut() {
    let fileName = name(String(repeating: "a", count: 200))

    XCTAssertEqual(fileName, "2026-12-05_18-21_" + String(repeating: "a", count: 80) + ".pdf")
  }

  func testATakenNameGetsANumber() {
    let first = name("Kancelářské potřeby")
    let second = name("Kancelářské potřeby", takenNames: [first])
    let third = name("Kancelářské potřeby", takenNames: [first, second])

    XCTAssertEqual(second, "2026-12-05_18-21_Kancelarske_potreby_2.pdf")
    XCTAssertEqual(third, "2026-12-05_18-21_Kancelarske_potreby_3.pdf")
  }

  func testUniquenessIgnoresCase() {
    XCTAssertEqual(
      name("Kancelářské potřeby", takenNames: ["2026-12-05_18-21_KANCELARSKE_POTREBY.PDF"]),
      "2026-12-05_18-21_Kancelarske_potreby_2.pdf"
    )
  }

  func testThePrefixIsTheLocalDateAndTimeWithLeadingZeros() {
    let earlyJanuary = TestData.date(2027, 1, 2, 7, 5)

    XCTAssertEqual(
      builder.fileName(purchaseDescription: "Káva", createdAt: earlyJanuary, takenNames: []),
      "2027-01-02_07-05_Kava.pdf"
    )
  }

  func testTheFolderIsReceiptsYearMonth() {
    XCTAssertEqual(builder.folder(for: evening, template: .standard), ["Účtenky", "2026", "12"])
    XCTAssertEqual(builder.folder(for: TestData.date(2027, 1, 2), template: .standard), ["Účtenky", "2027", "01"])
  }
}
