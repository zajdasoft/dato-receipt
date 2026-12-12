/// The design palette (`docs/ui/mobile/README.md`) and its dark counterpart.
/// Dark text colours keep at least 4.5:1 on their backgrounds, and the status
/// colours step up in lightness: in progress, success, attention. The paper
/// colours draw a physical receipt, so they stay light in dark mode.
public enum Palette {
  public static let background = PaletteColor(name: "background", light: 0xF5F6F3, dark: 0x111413)
  public static let surface = PaletteColor(name: "surface", light: 0xFFFFFF, dark: 0x1B1F1D)
  public static let border = PaletteColor(name: "border", light: 0xDDE1DA, dark: 0x2E3431)
  public static let divider = PaletteColor(name: "divider", light: 0xECEEEA, dark: 0x262B28)
  public static let inputBorder = PaletteColor(name: "inputBorder", light: 0xC9CEC6, dark: 0x4A524D)
  public static let ink = PaletteColor(name: "ink", light: 0x15181A, dark: 0xECEFEA)
  public static let secondaryText = PaletteColor(name: "secondaryText", light: 0x4A5056, dark: 0xA9B1AB)
  public static let tertiaryText = PaletteColor(name: "tertiaryText", light: 0x5B6168, dark: 0x8F9892)
  public static let mutedMark = PaletteColor(name: "mutedMark", light: 0x9AA19A, dark: 0x5E6661)
  public static let accent = PaletteColor(name: "accent", light: 0x1F5F4F, dark: 0x2A7A66)
  public static let accentText = PaletteColor(name: "accentText", light: 0x1F5F4F, dark: 0x7CC7B0)
  public static let onAccent = PaletteColor(name: "onAccent", light: 0xFFFFFF, dark: 0xFFFFFF)
  public static let readyOnAccent = PaletteColor(name: "readyOnAccent", light: 0x8BE0B0, dark: 0x9BE8BC)
  public static let disabledFill = PaletteColor(name: "disabledFill", light: 0xD9DDD6, dark: 0x2E3431)
  public static let readyDot = PaletteColor(name: "readyDot", light: 0x2E8B57, dark: 0x4CC38A)
  public static let success = PaletteColor(name: "success", light: 0x1F6B45, dark: 0x82D3A4)
  public static let successBackground = PaletteColor(name: "successBackground", light: 0xDCEFE3, dark: 0x173A29)
  public static let attention = PaletteColor(name: "attention", light: 0x8A4B08, dark: 0xF6D58A)
  public static let attentionBackground = PaletteColor(name: "attentionBackground", light: 0xFDF1D6, dark: 0x3A2C10)
  public static let inProgress = PaletteColor(name: "inProgress", light: 0x1E4C8A, dark: 0x8AA9E0)
  public static let inProgressBackground = PaletteColor(name: "inProgressBackground", light: 0xE7EEF8, dark: 0x1C2C47)
  public static let previewBackground = PaletteColor(name: "previewBackground", light: 0xE4E7E1, dark: 0x0A0C0B)
  public static let paper = PaletteColor(name: "paper", light: 0xFFFFFF, dark: 0xE9ECE7)
  public static let paperInk = PaletteColor(name: "paperInk", light: 0x15181A, dark: 0x23272A)
  public static let paperMark = PaletteColor(name: "paperMark", light: 0x9AA19A, dark: 0x8A918A)
  public static let paperEdge = PaletteColor(name: "paperEdge", light: 0xC9CEC6, dark: 0x6B736D)

  public static let all: [PaletteColor] = [
    background, surface, border, divider, inputBorder, ink, secondaryText, tertiaryText,
    mutedMark, accent, accentText, onAccent, readyOnAccent, disabledFill, readyDot, success,
    successBackground, attention, attentionBackground, inProgress, inProgressBackground,
    previewBackground, paper, paperInk, paperMark, paperEdge,
  ]
}
