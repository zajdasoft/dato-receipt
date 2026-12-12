import DesignSystem
import UIKit
import XCTest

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
      (Palette.secondaryText, Palette.background),
      (Palette.secondaryText, Palette.surface),
      (Palette.secondaryText, Palette.disabledFill),
      (Palette.tertiaryText, Palette.background),
      (Palette.tertiaryText, Palette.surface),
      (Palette.accentText, Palette.background),
      (Palette.accentText, Palette.surface),
      (Palette.onAccent, Palette.accent),
      (Palette.success, Palette.surface),
      (Palette.success, Palette.background),
      (Palette.attention, Palette.surface),
      (Palette.attention, Palette.background),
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
