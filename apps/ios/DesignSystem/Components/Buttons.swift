import SwiftUI

/// The accent button at the bottom of a screen; grey while disabled.
public struct PrimaryButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(Typography.emphasizedBody)
      .multilineTextAlignment(.center)
      .foregroundStyle(isEnabled ? Theme.onAccent : Theme.secondaryText)
      .padding(.horizontal, Spacing.medium)
      .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
      .background(isEnabled ? Theme.accent : Theme.disabledFill, in: RoundedRectangle(cornerRadius: Radius.button))
      .opacity(configuration.isPressed ? 0.85 : 1)
      .contentShape(RoundedRectangle(cornerRadius: Radius.button))
  }
}

/// The outlined button on the surface colour.
public struct SecondaryButtonStyle: ButtonStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(Typography.rowTitle)
      .multilineTextAlignment(.center)
      .foregroundStyle(Theme.ink)
      .padding(.horizontal, Spacing.medium)
      .frame(maxWidth: .infinity, minHeight: Size.secondaryButtonHeight)
      .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.button))
      .overlay(RoundedRectangle(cornerRadius: Radius.button).stroke(Theme.border, lineWidth: Size.borderWidth))
      .opacity(configuration.isPressed ? 0.7 : 1)
      .contentShape(RoundedRectangle(cornerRadius: Radius.button))
  }
}

/// A text button in the accent colour, for actions inside a card row.
public struct InlineButtonStyle: ButtonStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(Typography.chip.weight(.semibold))
      .foregroundStyle(Theme.accentText)
      .padding(.horizontal, Spacing.small)
      .frame(minHeight: Size.minimumTapTarget)
      .opacity(configuration.isPressed ? 0.6 : 1)
      .contentShape(Rectangle())
  }
}

#Preview("Buttons") {
  VStack(spacing: Spacing.small) {
    Button {} label: { Text(verbatim: "Uložit") }
      .buttonStyle(PrimaryButtonStyle())
    Button {} label: { Text(verbatim: "Uložit") }
      .buttonStyle(PrimaryButtonStyle())
      .disabled(true)
    Button {} label: { Text(verbatim: "Naskenovat znovu") }
      .buttonStyle(SecondaryButtonStyle())
    Button {} label: { Text(verbatim: "Odhlásit") }
      .buttonStyle(InlineButtonStyle())
  }
  .padding(Spacing.screenEdge)
  .background(Theme.background)
}
