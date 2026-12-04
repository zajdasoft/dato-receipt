import SwiftUI
import UIKit

/// A palette colour with its light and dark appearance, as sRGB hex.
struct PaletteColor: Sendable {
  let name: String
  let light: UInt32
  let dark: UInt32

  /// Resolves to `light` or `dark` with the system appearance.
  var uiColor: UIColor {
    let light = light
    let dark = dark
    return UIColor { traits in
      UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
    }
  }

  var color: Color {
    Color(uiColor: uiColor)
  }
}

/// The design palette (`docs/ui/mobile/README.md`) and its dark counterpart.
/// Dark text colours keep at least 4.5:1 on their backgrounds, and the status
/// colours step up in lightness: in progress, success, attention.
enum Palette {
  static let background = PaletteColor(name: "background", light: 0xF5F6F3, dark: 0x111413)
  static let surface = PaletteColor(name: "surface", light: 0xFFFFFF, dark: 0x1B1F1D)
  static let border = PaletteColor(name: "border", light: 0xDDE1DA, dark: 0x2E3431)
  static let divider = PaletteColor(name: "divider", light: 0xECEEEA, dark: 0x262B28)
  static let bottomBarBorder = PaletteColor(name: "bottomBarBorder", light: 0xE3E6E0, dark: 0x2B302D)
  static let inputBorder = PaletteColor(name: "inputBorder", light: 0xC9CEC6, dark: 0x4A524D)
  static let ink = PaletteColor(name: "ink", light: 0x15181A, dark: 0xECEFEA)
  static let secondaryText = PaletteColor(name: "secondaryText", light: 0x4A5056, dark: 0xA9B1AB)
  static let tertiaryText = PaletteColor(name: "tertiaryText", light: 0x5B6168, dark: 0x8F9892)
  static let mutedMark = PaletteColor(name: "mutedMark", light: 0x9AA19A, dark: 0x5E6661)
  static let paperLine = PaletteColor(name: "paperLine", light: 0xB9BFB8, dark: 0x4A524D)
  static let accent = PaletteColor(name: "accent", light: 0x1F5F4F, dark: 0x2A7A66)
  static let accentText = PaletteColor(name: "accentText", light: 0x1F5F4F, dark: 0x7CC7B0)
  static let onAccent = PaletteColor(name: "onAccent", light: 0xFFFFFF, dark: 0xFFFFFF)
  static let disabledFill = PaletteColor(name: "disabledFill", light: 0xD9DDD6, dark: 0x2E3431)
  static let readyDot = PaletteColor(name: "readyDot", light: 0x2E8B57, dark: 0x4CC38A)
  static let success = PaletteColor(name: "success", light: 0x1F6B45, dark: 0x82D3A4)
  static let successBackground = PaletteColor(name: "successBackground", light: 0xDCEFE3, dark: 0x173A29)
  static let attention = PaletteColor(name: "attention", light: 0x8A4B08, dark: 0xF6D58A)
  static let attentionBackground = PaletteColor(name: "attentionBackground", light: 0xFDF1D6, dark: 0x3A2C10)
  static let attentionBorder = PaletteColor(name: "attentionBorder", light: 0xE8C77A, dark: 0x6B5320)
  static let inProgress = PaletteColor(name: "inProgress", light: 0x1E4C8A, dark: 0x8AA9E0)
  static let inProgressBackground = PaletteColor(name: "inProgressBackground", light: 0xE7EEF8, dark: 0x1C2C47)

  static let all: [PaletteColor] = [
    background, surface, border, divider, bottomBarBorder, inputBorder, ink, secondaryText,
    tertiaryText, mutedMark, paperLine, accent, accentText, onAccent, disabledFill, readyDot,
    success, successBackground, attention, attentionBackground, attentionBorder, inProgress,
    inProgressBackground,
  ]
}

/// The colours views use; each follows the system appearance.
enum Theme {
  static let background = Palette.background.color
  static let surface = Palette.surface.color
  static let border = Palette.border.color
  static let divider = Palette.divider.color
  static let bottomBarBorder = Palette.bottomBarBorder.color
  static let inputBorder = Palette.inputBorder.color
  static let ink = Palette.ink.color
  static let secondaryText = Palette.secondaryText.color
  static let tertiaryText = Palette.tertiaryText.color
  static let mutedMark = Palette.mutedMark.color
  static let paperLine = Palette.paperLine.color
  /// Fill of the accent buttons; `onAccent` text sits on it.
  static let accent = Palette.accent.color
  /// The accent used as text: links, back links, tint.
  static let accentText = Palette.accentText.color
  static let onAccent = Palette.onAccent.color
  static let disabledFill = Palette.disabledFill.color
  static let readyDot = Palette.readyDot.color
  static let success = Palette.success.color
  static let successBackground = Palette.successBackground.color
  static let attention = Palette.attention.color
  static let attentionBackground = Palette.attentionBackground.color
  static let attentionBorder = Palette.attentionBorder.color
  static let inProgress = Palette.inProgress.color
  static let inProgressBackground = Palette.inProgressBackground.color

  static let screenPadding: CGFloat = 20
  static let minimumTapSize: CGFloat = 44

  static func toneForeground(_ tone: StatusTone) -> Color {
    switch tone {
    case .inProgress:
      inProgress
    case .attention:
      attention
    case .success:
      success
    }
  }

  static func toneBackground(_ tone: StatusTone) -> Color {
    switch tone {
    case .inProgress:
      inProgressBackground
    case .attention:
      attentionBackground
    case .success:
      successBackground
    }
  }
}

extension UIColor {
  convenience init(hex: UInt32) {
    self.init(
      red: CGFloat((hex >> 16) & 0xFF) / 255,
      green: CGFloat((hex >> 8) & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255,
      alpha: 1
    )
  }
}
