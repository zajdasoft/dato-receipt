import Foundation
import XCTest

final class ThemeUsageTests: XCTestCase {
  /// Views take colours only from `Theme`, which has a dark variant for each;
  /// a literal colour anywhere else would stay light in dark mode.
  func testNoSourceOutsideThePaletteUsesALiteralColour() throws {
    let literalColour = try NSRegularExpression(
      pattern: #"\b(Color|UIColor)\s*[(.]|\.(white|black|gray|red|green|blue|orange|yellow)\b"#
    )
    var scannedFiles = 0
    for folder in ["DatoReceipt", "DesignSystem"] {
      for file in SourceTree.swiftFiles(in: folder) where !file.hasSuffix("PaletteColor.swift") {
        scannedFiles += 1
        let source = try SourceTree.contents(of: file, in: folder)
        for (index, line) in source.components(separatedBy: .newlines).enumerated() {
          let range = NSRange(line.startIndex..., in: line)
          if literalColour.firstMatch(in: line, range: range) != nil {
            XCTFail("\(folder)/\(file):\(index + 1) uses a literal colour: \(line)")
          }
        }
      }
    }
    XCTAssertGreaterThan(scannedFiles, 40, "sources not found under \(SourceTree.root?.path ?? "nil")")
  }
}
