import DesignSystem
import SwiftUI

/// Screen 5 · Uloženo (`docs/ui/mobile/Done.dc.html`, online and offline).
struct DoneView: View {
  @State private var viewModel: DoneViewModel

  init(viewModel: DoneViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    FillingScrollView {
      VStack(spacing: Spacing.screenEdge) {
        Spacer(minLength: 0)
        outcome
        Spacer(minLength: 0)

        if viewModel.photoFailed {
          Text("photo.failed")
            .font(Typography.caption)
            .foregroundStyle(Theme.attention)
        }
        Button {
          Task { await viewModel.captureAnother() }
        } label: {
          Text(viewModel.captureAnotherTitle)
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityIdentifier(AccessibilityIdentifier.Done.scanAnother)

        Button {
          viewModel.backToReceipts()
        } label: {
          Text("done.backToReceipts")
        }
        .buttonStyle(SecondaryButtonStyle())
        .accessibilityIdentifier(AccessibilityIdentifier.Done.backToReceipts)
      }
      .screenPadding()
    }
    .screenStyle()
    .task {
      await viewModel.followUpload()
    }
  }

  private var outcome: some View {
    VStack(spacing: Spacing.extraLarge) {
      SavedCheckmark(accessibilityLabel: Text("done.illustration"))
      VStack(spacing: Spacing.small) {
        Text(viewModel.title)
          .font(Typography.screenTitle)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier(AccessibilityIdentifier.Done.title)
        Text(viewModel.message)
          .font(viewModel.paperCanBeThrownAway ? Typography.callout : Typography.callout.weight(.medium))
          .foregroundStyle(viewModel.paperCanBeThrownAway ? Theme.secondaryText : Theme.attention)
          .accessibilityIdentifier(AccessibilityIdentifier.Done.message)
      }
      .multilineTextAlignment(.center)

      VStack(alignment: .leading, spacing: Spacing.hairline) {
        Text(viewModel.purchaseDescription)
          .font(Typography.rowTitle)
        Text(viewModel.location)
          .font(Typography.caption)
          .foregroundStyle(Theme.tertiaryText)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Spacing.medium)
      .card()
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier(AccessibilityIdentifier.Done.location)
    }
  }
}
