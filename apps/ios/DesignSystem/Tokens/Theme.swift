import SwiftUI

/// The colours views use; each follows the system appearance.
public enum Theme {
  public static let background = Palette.background.color
  public static let surface = Palette.surface.color
  public static let border = Palette.border.color
  public static let divider = Palette.divider.color
  public static let inputBorder = Palette.inputBorder.color
  public static let ink = Palette.ink.color
  public static let secondaryText = Palette.secondaryText.color
  public static let tertiaryText = Palette.tertiaryText.color
  public static let mutedMark = Palette.mutedMark.color
  /// Fill of the accent buttons; `onAccent` text sits on it.
  public static let accent = Palette.accent.color
  /// The accent used as text: links, back links, tint.
  public static let accentText = Palette.accentText.color
  public static let onAccent = Palette.onAccent.color
  /// The ready dot inside an accent button.
  public static let readyOnAccent = Palette.readyOnAccent.color
  public static let disabledFill = Palette.disabledFill.color
  public static let readyDot = Palette.readyDot.color
  public static let success = Palette.success.color
  public static let successBackground = Palette.successBackground.color
  public static let attention = Palette.attention.color
  public static let attentionBackground = Palette.attentionBackground.color
  public static let inProgress = Palette.inProgress.color
  public static let inProgressBackground = Palette.inProgressBackground.color
  /// The well a scan is shown in.
  public static let previewBackground = Palette.previewBackground.color
  public static let paper = Palette.paper.color
  public static let paperInk = Palette.paperInk.color
  public static let paperMark = Palette.paperMark.color
  public static let paperEdge = Palette.paperEdge.color
}
