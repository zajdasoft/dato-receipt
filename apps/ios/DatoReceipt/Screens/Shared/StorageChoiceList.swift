import DesignSystem
import SwiftUI

/// The storage providers as one card: per provider its symbol, name and
/// account or folder, and Vybrat, Přihlásit or Odhlásit (a tick when chosen
/// and nothing is to be done). Used by Nastavení and the first-save question.
struct StorageChoiceList: View {
  let viewModel: StorageChoiceViewModel
  let onChoose: @MainActor (StorageProviderID) async -> Void
  let onSignIn: @MainActor (StorageProviderID) async -> Void
  let onSignOut: @MainActor (StorageProviderID) async -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.tight) {
      VStack(spacing: 0) {
        ForEach(Array(viewModel.options.enumerated()), id: \.element.id) { index, option in
          if index > 0 {
            CardDivider()
          }
          row(option)
        }
      }
      .card()
      if viewModel.signInProblem {
        Text("storage.signInProblem")
          .font(Typography.supporting)
          .foregroundStyle(Theme.attention)
          .accessibilityIdentifier(AccessibilityIdentifier.Storage.signInProblem)
      }
    }
  }

  private func row(_ option: StorageOption) -> some View {
    ListRow(title: Text(option.name), subtitle: Text(option.summary)) {
      Image(systemName: option.symbolName)
        .font(Typography.emphasizedBody)
        .foregroundStyle(option.isActive ? Theme.accentText : Theme.mutedMark)
        .frame(width: Size.minimumTapTarget / 2 + Spacing.small)
        .accessibilityHidden(true)
    } trailing: {
      trailing(option)
    }
    .accessibilityElement(children: .contain)
    .accessibilityValue(option.isActive ? Text("storage.inUse") : Text(verbatim: ""))
  }

  @ViewBuilder
  private func trailing(_ option: StorageOption) -> some View {
    let providerId = option.id.rawValue
    switch option.action {
    case .choose:
      button("storage.choose", identifier: AccessibilityIdentifier.Storage.choose(providerId)) {
        await onChoose(option.id)
      }
    case .signIn:
      button("storage.signIn", identifier: AccessibilityIdentifier.Storage.signIn(providerId)) {
        await onSignIn(option.id)
      }
    case .signOut:
      button("storage.signOut", identifier: AccessibilityIdentifier.Storage.signOut(providerId)) {
        await onSignOut(option.id)
      }
    case .inUse:
      Image(systemName: "checkmark")
        .font(Typography.rowTitle)
        .foregroundStyle(Theme.accentText)
        .accessibilityLabel(Text("storage.inUse"))
        .accessibilityIdentifier(AccessibilityIdentifier.Storage.inUse(providerId))
    }
  }

  private func button(
    _ title: LocalizedStringKey,
    identifier: String,
    action: @escaping @MainActor () async -> Void
  ) -> some View {
    Button {
      Task { await action() }
    } label: {
      Text(title)
    }
    .buttonStyle(InlineButtonStyle())
    .disabled(viewModel.isWorking)
    .accessibilityIdentifier(identifier)
  }
}
