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
          .font(viewModel.isStored ? Typography.callout : Typography.callout.weight(.medium))
          .foregroundStyle(viewModel.isStored ? Theme.secondaryText : Theme.attention)
          .accessibilityIdentifier(AccessibilityIdentifier.Done.message)
      }
      .multilineTextAlignment(.center)

      if viewModel.waitsForSignIn {
        Button {
          Task { await viewModel.signIn() }
        } label: {
          Text("storage.signIn")
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(viewModel.storageChoice.isWorking)
        .accessibilityIdentifier(AccessibilityIdentifier.Done.signIn)
      }
      if viewModel.storageChoice.signInProblem {
        Text("storage.signInProblem")
          .font(Typography.supporting)
          .foregroundStyle(Theme.attention)
          .multilineTextAlignment(.center)
      }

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
