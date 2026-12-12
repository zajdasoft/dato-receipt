import SwiftUI

/// The chevron link at the top left that leads back.
public struct BackLink: View {
  private let title: Text
  private let action: () -> Void

  public init(title: Text, action: @escaping () -> Void) {
    self.title = title
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      HStack(spacing: Spacing.tight) {
        Image(systemName: "chevron.left")
          .font(Typography.link.weight(.semibold))
          .accessibilityHidden(true)
        title
          .font(Typography.link)
      }
      .frame(minHeight: Size.minimumTapTarget)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .foregroundStyle(Theme.accentText)
  }
}

#Preview("Back link") {
  BackLink(title: Text(verbatim: "Účtenky")) {}
    .padding(Spacing.screenEdge)
    .background(Theme.background)
}
