import SwiftUI
import UIKit

/// A palette colour with its light and dark appearance, as sRGB hex.
public struct PaletteColor: Sendable {
  public let name: String
  public let light: UInt32
  public let dark: UInt32

  public init(name: String, light: UInt32, dark: UInt32) {
    self.name = name
    self.light = light
    self.dark = dark
  }

  /// Resolves to `light` or `dark` with the system appearance.
  public var uiColor: UIColor {
    let light = light
    let dark = dark
    return UIColor { traits in
      UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
    }
  }

  public var color: Color {
    Color(uiColor: uiColor)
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
