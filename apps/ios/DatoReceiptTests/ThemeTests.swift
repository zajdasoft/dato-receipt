import UIKit
import XCTest
@testable import DatoReceipt

final class ThemeTests: XCTestCase {
  func testEveryTextColourMeetsContrastInLightAndDark() {
    for (text, background) in Self.textPairs() {
      XCTAssertGreaterThanOrEqual(
        Self.contrast(text.light, background.light), 4.5, "light: \(text.name) on \(background.name)"
      )
      XCTAssertGreaterThanOrEqual(
        Self.contrast(text.dark, background.dark), 4.5, "dark: \(text.name) on \(background.name)"
      )
    }
  }

  func testEveryPaletteColourHasItsOwnDarkVariant() {
    XCTAssertEqual(Set(Palette.all.map(\.name)).count, Palette.all.count)
    for colour in Palette.all where colour.name != Palette.onAccent.name {
      XCTAssertNotEqual(colour.light, colour.dark, colour.name)
    }
  }

  func testDarkBackgroundsAreDarkAndDarkTextIsLight() {
    for colour in [Palette.background, Palette.surface] {
      XCTAssertLessThan(Self.luminance(colour.dark), 0.05, colour.name)
    }
    XCTAssertGreaterThan(Self.luminance(Palette.ink.dark), 0.7)
  }

  func testDarkStatusColoursDifferInLightness() {
    let lightness = [Palette.inProgress, Palette.success, Palette.attention]
      .map { Self.luminance($0.dark) }
      .sorted()
    for (darker, lighter) in zip(lightness, lightness.dropFirst()) {
      XCTAssertGreaterThan(lighter - darker, 0.1)
    }
  }

  func testPaletteColoursResolveByAppearance() {
    for colour in Palette.all {
      let dark = colour.uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
      let light = colour.uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
      XCTAssertEqual(Self.hex(of: dark), colour.dark, colour.name)
      XCTAssertEqual(Self.hex(of: light), colour.light, colour.name)
    }
  }

  private static func textPairs() -> [(PaletteColor, PaletteColor)] {
    [
      (Palette.ink, Palette.background),
      (Palette.ink, Palette.surface),
      (Palette.ink, Palette.attentionBackground),
      (Palette.secondaryText, Palette.background),
      (Palette.secondaryText, Palette.surface),
      (Palette.tertiaryText, Palette.background),
      (Palette.tertiaryText, Palette.surface),
      (Palette.accentText, Palette.background),
      (Palette.accentText, Palette.surface),
      (Palette.onAccent, Palette.accent),
      (Palette.success, Palette.successBackground),
      (Palette.success, Palette.surface),
      (Palette.attention, Palette.attentionBackground),
      (Palette.attention, Palette.surface),
      (Palette.inProgress, Palette.inProgressBackground),
      (Palette.inProgress, Palette.surface),
    ]
  }

  private static func luminance(_ hex: UInt32) -> Double {
    func channel(_ value: UInt32) -> Double {
      let fraction = Double(value & 0xFF) / 255
      return fraction <= 0.03928 ? fraction / 12.92 : pow((fraction + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * channel(hex >> 16) + 0.7152 * channel(hex >> 8) + 0.0722 * channel(hex)
  }

  private static func contrast(_ first: UInt32, _ second: UInt32) -> Double {
    let lighter = max(luminance(first), luminance(second))
    let darker = min(luminance(first), luminance(second))
    return (lighter + 0.05) / (darker + 0.05)
  }

  private static func hex(of colour: UIColor) -> UInt32 {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    colour.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    func byte(_ component: CGFloat) -> UInt32 {
      UInt32(max(0, min(255, (component * 255).rounded())))
    }
    return byte(red) << 16 | byte(green) << 8 | byte(blue)
  }
}

final class ThemeUsageTests: XCTestCase {
  /// Views take colours only from `Theme`, which has a dark variant for each;
  /// a literal colour anywhere else would stay light in dark mode.
  func testNoSourceOutsideTheThemeUsesALiteralColour() throws {
    let sourceRoot = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("DatoReceipt")
    let literalColour = try NSRegularExpression(
      pattern: #"\b(Color|UIColor)\s*[(.]|\.(white|black|gray|red|green|blue|orange|yellow)\b"#
    )
    var scannedFiles = 0
    let enumerator = FileManager.default.enumerator(at: sourceRoot, includingPropertiesForKeys: nil)
    while let url = enumerator?.nextObject() as? URL {
      guard url.pathExtension == "swift", url.lastPathComponent != "Theme.swift" else {
        continue
      }
      scannedFiles += 1
      let source = try String(contentsOf: url, encoding: .utf8)
      for (index, line) in source.components(separatedBy: .newlines).enumerated() {
        let range = NSRange(line.startIndex..., in: line)
        if literalColour.firstMatch(in: line, range: range) != nil {
          XCTFail("\(url.lastPathComponent):\(index + 1) uses a literal colour: \(line)")
        }
      }
    }
    XCTAssertGreaterThan(scannedFiles, 10, "app sources not found at \(sourceRoot.path)")
  }
}
