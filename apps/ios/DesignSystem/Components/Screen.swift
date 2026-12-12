import SwiftUI

extension View {
  /// The frame every screen shares: the palette's background behind the whole
  /// screen, ink as the text colour, and no system navigation bar (the screens
  /// draw their own back links, as the design does).
  public func screenStyle() -> some View {
    self
      .foregroundStyle(Theme.ink)
      .background(Theme.background.ignoresSafeArea())
      .toolbar(.hidden, for: .navigationBar)
  }

  /// The margins of a screen's content.
  public func screenPadding() -> some View {
    self
      .padding(.top, Spacing.screenTop)
      .padding(.horizontal, Spacing.screenEdge)
      .padding(.bottom, Spacing.screenBottom)
  }
}

/// A scroll view whose content is at least as tall as the screen, so a layout
/// can push buttons to the bottom yet still scroll at large text sizes.
public struct FillingScrollView<Content: View>: View {
  private let content: Content

  public init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  public var body: some View {
    GeometryReader { proxy in
      ScrollView {
        content
          .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .top)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }
}

/// The small dot between two pieces of metadata, as in "Dnes 18:21 · Uloženo".
public struct MetadataSeparator: View {
  public init() {}

  public var body: some View {
    Circle()
      .fill(Theme.tertiaryText)
      .frame(width: 3, height: 3)
      .accessibilityHidden(true)
  }
}

#Preview("Screen") {
  FillingScrollView {
    VStack(spacing: Spacing.large) {
      BackLink(title: Text(verbatim: "Účtenky")) {}
        .frame(maxWidth: .infinity, alignment: .leading)
      HStack(spacing: Spacing.tight) {
        Text(verbatim: "Dnes 18:21")
        MetadataSeparator()
        StatusBadge(Text(verbatim: "Uloženo"), tone: .success)
      }
      Spacer(minLength: 0)
      Button {} label: { Text(verbatim: "Uložit") }
        .buttonStyle(PrimaryButtonStyle())
    }
    .screenPadding()
  }
  .screenStyle()
}
