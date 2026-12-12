import DesignSystem
import SwiftUI

/// Screen 7 · Nastavení (`docs/ui/mobile/Settings.dc.html`). Rows without
/// behaviour in this build (another scanner) are left out; the scanner
/// address and Diagnostika skeneru are added for the DS-80W (#14), Úložiště
/// replaces the OneDrive folder (#16).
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
        ListRow(title: Text("settings.scanner.address"), subtitle: Text("settings.scanner.addressHint")) {
          TextField(text: $viewModel.addressDraft, prompt: Text(verbatim: "192.168.223.1")) {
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
      if let location = viewModel.storageChoice.activeLocation {
        Text(location)
          .font(Typography.caption)
          .foregroundStyle(Theme.tertiaryText)
          .accessibilityIdentifier(AccessibilityIdentifier.Storage.location)
      }
    }
  }

  private var scannerTitle: Text {
    guard let name = viewModel.scannerName else {
      return Text("settings.scanner.none")
    }
    return Text(name)
  }
}
