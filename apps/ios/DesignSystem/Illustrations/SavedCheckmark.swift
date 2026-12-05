import SwiftUI

/// The tick in a circle on the saved screen.
public struct SavedCheckmark: View {
  private let accessibilityLabel: Text

  public init(accessibilityLabel: Text) {
    self.accessibilityLabel = accessibilityLabel
  }

  public var body: some View {
    ZStack {
      Circle()
        .fill(Theme.successBackground)
      Image(systemName: "checkmark")
        .font(.system(size: 40, weight: .bold))
        .foregroundStyle(Theme.success)
    }
    .frame(width: 96, height: 96)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityAddTraits(.isImage)
  }
}

#Preview("Saved checkmark") {
  SavedCheckmark(accessibilityLabel: Text(verbatim: "Uloženo"))
    .padding(Spacing.screenEdge)
    .background(Theme.background)
}
