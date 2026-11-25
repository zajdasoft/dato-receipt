import SwiftUI

/// Colours from the design palette (`docs/ui/mobile/README.md`).
enum Theme {
  static let background = Color(hex: 0xF5F6F3)
  static let surface = Color(hex: 0xFFFFFF)
  static let border = Color(hex: 0xDDE1DA)
  static let divider = Color(hex: 0xECEEEA)
  static let bottomBarBorder = Color(hex: 0xE3E6E0)
  static let inputBorder = Color(hex: 0xC9CEC6)
  static let ink = Color(hex: 0x15181A)
  static let secondaryText = Color(hex: 0x4A5056)
  static let tertiaryText = Color(hex: 0x5B6168)
  static let mutedMark = Color(hex: 0x9AA19A)
  static let paperLine = Color(hex: 0xB9BFB8)
  static let accent = Color(hex: 0x1F5F4F)
  static let onAccent = Color(hex: 0xFFFFFF)
  static let disabledFill = Color(hex: 0xD9DDD6)
  static let readyDot = Color(hex: 0x2E8B57)
  static let success = Color(hex: 0x1F6B45)
  static let successBackground = Color(hex: 0xDCEFE3)
  static let attention = Color(hex: 0x8A4B08)
  static let attentionBackground = Color(hex: 0xFDF1D6)
  static let attentionBorder = Color(hex: 0xE8C77A)
  static let inProgress = Color(hex: 0x1E4C8A)
  static let inProgressBackground = Color(hex: 0xE7EEF8)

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

extension Color {
  init(hex: UInt32) {
    self.init(
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255
    )
  }
}
