import DesignSystem
import SwiftUI

/// Screen 7 · Nastavení (`docs/ui/mobile/Settings.dc.html`). Rows without
/// behaviour in this build (another scanner) are left out; the scanner
/// address and Diagnostika skeneru are added for the DS-80W (#14), Úložiště
/// replaces the OneDrive folder (#16) and becomes a single choice with a
/// folder template; the address is found automatically unless typed (#21).
struct SettingsView: View {
  @State private var viewModel: SettingsViewModel

  init(viewModel: SettingsViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    FillingScrollView {
      VStack(alignment: .leading, spacing: Spacing.large) {
        BackLink(title: Text("navigation.receipts")) {
          viewModel.back()
        }
        .accessibilityIdentifier(AccessibilityIdentifier.Settings.back)

        Text("settings.title")
          .font(Typography.pageTitle)
          .accessibilityAddTraits(.isHeader)

        scannerGroup
        storageGroup
        diagnosticsGroup

        Spacer(minLength: 0)
        Text(viewModel.version)
          .font(Typography.caption)
          .foregroundStyle(Theme.tertiaryText)
          .frame(maxWidth: .infinity)
          .accessibilityIdentifier(AccessibilityIdentifier.Settings.version)
      }
      .screenPadding()
    }
    .screenStyle()
    .task {
      await viewModel.keepScannerStatusFresh()
    }
  }

  private var scannerGroup: some View {
    VStack(spacing: Spacing.tight) {
      SectionHeading(Text("settings.scanner.heading"))
      VStack(spacing: 0) {
        ListRow(title: scannerTitle, subtitle: Text("settings.scanner.connection")) {
          ScannerStateChip(
            Text(viewModel.scannerStatus),
            indicator: viewModel.scannerConnection.indicator,
            placement: .inline
          )
        }
        CardDivider()
        ListRow(title: Text("settings.scanner.address"), subtitle: Text(viewModel.addressHint)) {
          TextField(text: $viewModel.addressDraft, prompt: Text("settings.scanner.automatic")) {
            Text("settings.scanner.address")
          }
          .font(Typography.body)
          .multilineTextAlignment(.trailing)
          .keyboardType(.numbersAndPunctuation)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .submitLabel(.done)
          .onSubmit {
            Task { await viewModel.saveAddress() }
          }
          .accessibilityIdentifier(AccessibilityIdentifier.Settings.scannerAddress)
        }
      }
      .card()
    }
  }

  private var diagnosticsGroup: some View {
    VStack(alignment: .leading, spacing: Spacing.tight) {
      SectionHeading(Text("settings.diagnostics.heading"))
      ListRow(title: Text(viewModel.diagnosticsSummary), subtitle: Text("settings.diagnostics.hint")) {
        if let file = viewModel.diagnosticsFile {
          ShareLink(item: file) {
            Text("settings.diagnostics.share")
          }
          .buttonStyle(InlineButtonStyle())
          .accessibilityIdentifier(AccessibilityIdentifier.Settings.shareDiagnostics)
        }
      }
      .card()
    }
  }

  private var storageGroup: some View {
    VStack(alignment: .leading, spacing: Spacing.tight) {
      SectionHeading(Text("settings.storage.heading"))
      StorageChoiceList(
        viewModel: viewModel.storageChoice,
        onChoose: viewModel.storageChoice.choose,
        onSignIn: viewModel.storageChoice.signIn,
        onSignOut: viewModel.storageChoice.signOut
      )
      if viewModel.storageChoice.hasActiveStorage {
        folderTemplate
      }
      if let location = viewModel.storageChoice.activeLocation {
        Text(location)
          .font(Typography.caption)
          .foregroundStyle(Theme.tertiaryText)
          .accessibilityIdentifier(AccessibilityIdentifier.Storage.location)
      }
    }
  }

  private var folderTemplate: some View {
    @Bindable var storageChoice = viewModel.storageChoice
    return VStack(alignment: .leading, spacing: Spacing.hairline) {
      Text("settings.storage.template")
        .font(Typography.rowTitle)
        .foregroundStyle(Theme.ink)
      TextField(text: $storageChoice.templateDraft, prompt: Text(verbatim: FolderTemplate.standard.text)) {
        Text("settings.storage.template")
      }
      .font(Typography.body)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .submitLabel(.done)
      .onSubmit {
        storageChoice.saveTemplate()
      }
      .onDisappear {
        storageChoice.saveTemplate()
      }
      .accessibilityIdentifier(AccessibilityIdentifier.Settings.folderTemplate)
      if let problem = storageChoice.templateProblem {
        Text(problem.message)
          .font(Typography.supporting)
          .foregroundStyle(Theme.attention)
          .accessibilityIdentifier(AccessibilityIdentifier.Settings.folderTemplateProblem)
      } else {
        Text("settings.storage.template.hint")
          .font(Typography.caption)
          .foregroundStyle(Theme.tertiaryText)
      }
    }
    .padding(Spacing.medium)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card()
  }

  private var scannerTitle: Text {
    guard let name = viewModel.scannerName else {
      return Text("settings.scanner.none")
    }
    return Text(name)
  }
}
