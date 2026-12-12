import SwiftUI

/// A rounded card on the surface colour with the palette's border.
public struct CardBackground: ViewModifier {
  public init() {}

  public func body(content: Content) -> some View {
    content
      .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.card))
      .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(Theme.border, lineWidth: Size.borderWidth))
  }
}

extension View {
  /// Puts the view on a card.
  public func card() -> some View {
    modifier(CardBackground())
  }
}

/// The line between two rows of a card.
public struct CardDivider: View {
  public init() {}

  public var body: some View {
    Rectangle()
      .fill(Theme.divider)
      .frame(height: Size.borderWidth)
  }
}

/// The small capitalised heading above a group.
public struct SectionHeading: View {
  private let text: Text

  public init(_ text: Text) {
    self.text = text
  }

  public var body: some View {
    text
      .font(Typography.sectionHeading)
      .textCase(.uppercase)
      .kerning(0.8)
      .foregroundStyle(Theme.tertiaryText)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityAddTraits(.isHeader)
  }
}

#Preview("Card") {
  VStack(spacing: Spacing.small) {
    SectionHeading(Text(verbatim: "Historie"))
    VStack(spacing: 0) {
      Text(verbatim: "První řádek").padding(Spacing.medium)
      CardDivider()
      Text(verbatim: "Druhý řádek").padding(Spacing.medium)
    }
    .frame(maxWidth: .infinity)
    .card()
  }
  .padding(Spacing.screenEdge)
  .background(Theme.background)
}
