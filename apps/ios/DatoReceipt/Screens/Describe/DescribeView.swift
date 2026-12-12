import DesignSystem
import SwiftUI

/// Screen 4 · Popiš svůj nákup (`docs/ui/mobile/Describe.dc.html`).
struct DescribeView: View {
  @State private var viewModel: DescribeViewModel

  init(viewModel: DescribeViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    FillingScrollView {
      VStack(alignment: .leading, spacing: Spacing.large) {
        BackLink(title: Text(viewModel.backTitle)) {
          viewModel.back()
        }
        .accessibilityIdentifier(AccessibilityIdentifier.Describe.back)

        Text("describe.title")
          .font(Typography.pageTitle)
          .accessibilityAddTraits(.isHeader)
        Text("describe.hint")
          .font(Typography.supporting)
          .foregroundStyle(Theme.secondaryText)
        TextArea(text: $viewModel.text, placeholder: Text("describe.placeholder"))
          .accessibilityLabel(Text("describe.hint"))
          .accessibilityIdentifier(AccessibilityIdentifier.Describe.text)

        Spacer(minLength: 0)
        saveArea
      }
      .screenPadding()
    }
    .screenStyle()
    .sheet(isPresented: $viewModel.isChoosingStorage) {
      storageChoice
    }
  }

  /// "Kam ukládat účtenky?": the providers; picking one (and signing in) saves.
  private var storageChoice: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.large) {
        Text("storage.choice.title")
          .font(Typography.pageTitle)
          .accessibilityAddTraits(.isHeader)
        Text("storage.choice.hint")
          .font(Typography.supporting)
          .foregroundStyle(Theme.secondaryText)
        StorageChoiceList(
          viewModel: viewModel.storageChoice,
          onChoose: viewModel.chooseStorage,
          onSignIn: viewModel.chooseStorage,
          onSignOut: viewModel.storageChoice.signOut
        )
      }
      .screenPadding()
      .padding(.top, Spacing.large)
    }
    .screenStyle()
    .presentationBackground(Theme.background)
  }

  private var saveArea: some View {
    VStack(spacing: Spacing.small) {
      if viewModel.needsStorage {
        Text("describe.needsStorage")
          .font(Typography.supporting)
          .foregroundStyle(Theme.secondaryText)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier(AccessibilityIdentifier.Describe.needsStorage)
      }
      if viewModel.saveFailed {
        Text("describe.saveFailed")
          .font(Typography.supporting)
          .foregroundStyle(Theme.attention)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier(AccessibilityIdentifier.Describe.saveFailed)
      }
      Button {
        Task { await viewModel.save() }
      } label: {
        if viewModel.isBusy {
          HStack(spacing: Spacing.small) {
            ProgressView()
            Text("describe.saving")
          }
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier(AccessibilityIdentifier.Describe.saving)
        } else {
          Text("describe.save")
        }
      }
      .buttonStyle(PrimaryButtonStyle())
      .disabled(!viewModel.canSave)
      .accessibilityIdentifier(AccessibilityIdentifier.Describe.save)

      if viewModel.needsDescription {
        Text("describe.saveNeedsText")
          .font(Typography.caption)
          .foregroundStyle(Theme.tertiaryText)
          .accessibilityIdentifier(AccessibilityIdentifier.Describe.saveHint)
      }
    }
    .frame(maxWidth: .infinity)
  }
}
