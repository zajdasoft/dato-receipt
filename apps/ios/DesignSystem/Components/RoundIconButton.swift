import SwiftUI

/// The round outlined icon of the screen header (settings gear, more actions).
/// Use it as a button or menu label; it carries no action of its own.
public struct RoundIcon: View {
  private let systemImage: String

  public init(systemImage: String) {
    self.systemImage = systemImage
  }

  public var body: some View {
    Image(systemName: systemImage)
      .font(Typography.emphasizedBody)
      .foregroundStyle(Theme.ink)
      .frame(width: Size.minimumTapTarget, height: Size.minimumTapTarget)
      .background(Theme.surface, in: Circle())
      .overlay(Circle().stroke(Theme.border, lineWidth: Size.borderWidth))
      .contentShape(Circle())
  }
}

/// A `RoundIcon` that is a button; `accessibilityLabel` names what it does.
public struct RoundIconButton: View {
  private let systemImage: String
  private let accessibilityLabel: Text
  private let action: () -> Void

  public init(systemImage: String, accessibilityLabel: Text, action: @escaping () -> Void) {
    self.systemImage = systemImage
    self.accessibilityLabel = accessibilityLabel
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      RoundIcon(systemImage: systemImage)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(accessibilityLabel)
  }
}

#Preview("Round icon button") {
  RoundIconButton(systemImage: "gearshape", accessibilityLabel: Text(verbatim: "Nastavení")) {}
    .padding(Spacing.screenEdge)
    .background(Theme.background)
}
