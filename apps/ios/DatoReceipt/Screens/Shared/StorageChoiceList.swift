import DesignSystem
import SwiftUI

/// The storage providers as a single choice on one card — tap a row to
/// choose it, the chosen one has a tick — and under it a card with the
/// sign-in row of every provider with accounts (Přihlásit, Odhlásit). Used by
/// Nastavení and the first-save question.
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
      if !viewModel.accounts.isEmpty {
        VStack(spacing: 0) {
          ForEach(Array(viewModel.accounts.enumerated()), id: \.element.id) { index, account in
            if index > 0 {
              CardDivider()
            }
            accountRow(account)
          }
        }
        .card()
      }
      if viewModel.signInProblem {
        Text("storage.signInProblem")
          .font(Typography.supporting)
          .foregroundStyle(Theme.attention)
          .accessibilityIdentifier(AccessibilityIdentifier.Storage.signInProblem)
      }
    }
  }

  private func row(_ option: StorageOption) -> some View {
    Button {
      Task { await onChoose(option.id) }
    } label: {
      ListRow(title: Text(option.name), subtitle: Text(option.summary)) {
        Image(systemName: option.symbolName)
          .font(Typography.emphasizedBody)
          .foregroundStyle(option.isActive ? Theme.accentText : Theme.mutedMark)
          .frame(width: Size.minimumTapTarget / 2 + Spacing.small)
          .accessibilityHidden(true)
      } trailing: {
        Image(systemName: "checkmark")
          .font(Typography.rowTitle)
          .foregroundStyle(Theme.accentText)
          .opacity(option.isActive ? 1 : 0)
          .accessibilityHidden(true)
      }
    }
    .buttonStyle(.plain)
    .disabled(viewModel.isWorking)
    .accessibilityValue(option.isActive ? Text("storage.inUse") : Text(verbatim: ""))
    .accessibilityAddTraits(option.isActive ? .isSelected : [])
    .accessibilityIdentifier(
      option.isActive
        ? AccessibilityIdentifier.Storage.inUse(option.id.rawValue)
        : AccessibilityIdentifier.Storage.choose(option.id.rawValue)
    )
  }

  private func accountRow(_ account: StorageAccount) -> some View {
    ListRow(
      title: Text("storage.accountRow \(String(localized: account.name))"),
      subtitle: account.isSignedIn ? Text("storage.signedIn") : Text("storage.signedOut")
    ) {
      if account.isSignedIn {
        button("storage.signOut", identifier: AccessibilityIdentifier.Storage.signOut(account.id.rawValue)) {
          await onSignOut(account.id)
        }
      } else {
        button("storage.signIn", identifier: AccessibilityIdentifier.Storage.signIn(account.id.rawValue)) {
          await onSignIn(account.id)
        }
      }
    }
    .accessibilityElement(children: .contain)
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
