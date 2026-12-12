import SwiftUI

/// A card row: an optional leading view, a title with a subtitle, and a trailing view.
public struct ListRow<Leading: View, Trailing: View>: View {
  private let title: Text
  private let subtitle: Text
  private let leading: Leading
  private let trailing: Trailing

  public init(
    title: Text,
    subtitle: Text,
    @ViewBuilder leading: () -> Leading,
    @ViewBuilder trailing: () -> Trailing
  ) {
    self.title = title
    self.subtitle = subtitle
    self.leading = leading()
    self.trailing = trailing()
  }

  public var body: some View {
    HStack(spacing: Spacing.medium) {
      leading
      VStack(alignment: .leading, spacing: Spacing.hairline) {
        title
          .font(Typography.rowTitle)
          .foregroundStyle(Theme.ink)
          .lineLimit(1)
        subtitle
          .font(Typography.caption)
          .foregroundStyle(Theme.tertiaryText)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      trailing
    }
    .padding(.vertical, Spacing.medium)
    .padding(.horizontal, Spacing.medium)
    .frame(minHeight: Size.minimumTapTarget)
    .contentShape(Rectangle())
  }
}

extension ListRow where Leading == EmptyView {
  /// A row without a leading view.
  public init(title: Text, subtitle: Text, @ViewBuilder trailing: () -> Trailing) {
    self.init(title: title, subtitle: subtitle, leading: { EmptyView() }, trailing: trailing)
  }
}

/// The chevron at the end of a row that opens something.
public struct DisclosureChevron: View {
  public init() {}

  public var body: some View {
    Image(systemName: "chevron.right")
      .font(Typography.caption.weight(.semibold))
      .foregroundStyle(Theme.mutedMark)
      .accessibilityHidden(true)
  }
}

#Preview("List rows") {
  VStack(spacing: 0) {
    ListRow(title: Text(verbatim: "Lana a karabiny na zakázku Novák"), subtitle: Text(verbatim: "Dnes 18:21")) {
      ReceiptThumbnail()
    } trailing: {
      StatusBadge(Text(verbatim: "Nahrává se…"), tone: .inProgress, highlighted: true)
    }
    CardDivider()
    ListRow(title: Text(verbatim: "Složka"), subtitle: Text(verbatim: "Účtenky › rok › měsíc")) {
      DisclosureChevron()
    }
  }
  .card()
  .padding(Spacing.screenEdge)
  .background(Theme.background)
}
