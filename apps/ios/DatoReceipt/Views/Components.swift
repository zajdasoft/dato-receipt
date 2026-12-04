import SwiftUI

/// The accent button at the bottom of a screen; grey while disabled.
struct PrimaryButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .multilineTextAlignment(.center)
      .foregroundStyle(isEnabled ? Theme.onAccent : Theme.secondaryText)
      .padding(.horizontal, 16)
      .frame(maxWidth: .infinity, minHeight: 54)
      .background(isEnabled ? Theme.accent : Theme.disabledFill, in: RoundedRectangle(cornerRadius: 16))
      .opacity(configuration.isPressed ? 0.85 : 1)
      .contentShape(RoundedRectangle(cornerRadius: 16))
  }
}

/// The white outlined button.
struct SecondaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.callout.weight(.semibold))
      .multilineTextAlignment(.center)
      .foregroundStyle(Theme.ink)
      .padding(.horizontal, 16)
      .frame(maxWidth: .infinity, minHeight: 52)
      .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
      .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border, lineWidth: 1))
      .opacity(configuration.isPressed ? 0.7 : 1)
      .contentShape(RoundedRectangle(cornerRadius: 16))
  }
}

/// The chevron link at the top left that leads back.
struct BackLink: View {
  let title: LocalizedStringKey
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: "chevron.left")
          .font(.body.weight(.semibold))
          .accessibilityHidden(true)
        Text(title)
          .font(.callout.weight(.medium))
      }
      .frame(minHeight: Theme.minimumTapSize)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .foregroundStyle(Theme.accentText)
  }
}

/// A white rounded card with the palette's border.
struct CardBackground: ViewModifier {
  var cornerRadius: CGFloat = 16
  var borderColor: Color = Theme.border

  func body(content: Content) -> some View {
    content
      .background(Theme.surface, in: RoundedRectangle(cornerRadius: cornerRadius))
      .overlay(RoundedRectangle(cornerRadius: cornerRadius).stroke(borderColor, lineWidth: 1))
  }
}

extension View {
  func card(cornerRadius: CGFloat = 16, borderColor: Color = Theme.border) -> some View {
    modifier(CardBackground(cornerRadius: cornerRadius, borderColor: borderColor))
  }
}

/// The small green dot of a ready scanner. Decorative: the text next to it says the state.
struct StatusDot: View {
  var body: some View {
    Circle()
      .fill(Theme.readyDot)
      .frame(width: 9, height: 9)
      .accessibilityHidden(true)
  }
}

/// The small uppercase heading above a group.
struct SectionHeading: View {
  let text: Text

  var body: some View {
    text
      .font(.footnote.weight(.semibold))
      .textCase(.uppercase)
      .kerning(0.8)
      .foregroundStyle(Theme.tertiaryText)
      .accessibilityAddTraits(.isHeader)
  }
}

/// A receipt state as a small tinted badge.
struct StatusBadge: View {
  let status: ReceiptStatus

  var body: some View {
    Text(status.label)
      .font(.caption.weight(.semibold))
      .padding(.vertical, 3)
      .padding(.horizontal, 8)
      .foregroundStyle(Theme.toneForeground(status.tone))
      .background(Theme.toneBackground(status.tone), in: RoundedRectangle(cornerRadius: 10))
  }
}

/// A scroll view whose content is at least as tall as the screen, so a layout
/// can push buttons to the bottom yet still scroll at large text sizes.
struct FillingScrollView<Content: View>: View {
  @ViewBuilder let content: () -> Content

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        content()
          .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .top)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }
}
