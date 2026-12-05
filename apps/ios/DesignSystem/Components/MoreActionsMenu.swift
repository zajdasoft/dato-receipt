import SwiftUI

/// The ⋯ button that opens a menu of actions. It is the system menu, so it
/// behaves like every other iOS menu; destructive items use `Button(role: .destructive)`.
public struct MoreActionsMenu<Items: View>: View {
  private let accessibilityLabel: Text
  private let items: Items

  public init(accessibilityLabel: Text, @ViewBuilder items: () -> Items) {
    self.accessibilityLabel = accessibilityLabel
    self.items = items()
  }

  public var body: some View {
    Menu {
      items
    } label: {
      RoundIcon(systemImage: "ellipsis")
    }
    .accessibilityLabel(accessibilityLabel)
  }
}

#Preview("More actions menu") {
  MoreActionsMenu(accessibilityLabel: Text(verbatim: "Další akce")) {
    Button {} label: { Label { Text(verbatim: "Naskenovat znovu") } icon: { Image(systemName: "scanner") } }
    Button {} label: { Label { Text(verbatim: "Opravit popis") } icon: { Image(systemName: "pencil") } }
    Button(role: .destructive) {} label: { Label { Text(verbatim: "Odstranit") } icon: { Image(systemName: "trash") } }
  }
  .padding(Spacing.screenEdge)
  .background(Theme.background)
}
