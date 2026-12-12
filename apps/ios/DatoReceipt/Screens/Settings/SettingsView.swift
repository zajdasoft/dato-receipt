import DesignSystem
import SwiftUI
import UniformTypeIdentifiers

/// Screen 7 · Nastavení (`docs/ui/mobile/Settings.dc.html`). Rows without
/// behaviour in this build (another scanner, signing out) are left out.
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
        oneDriveGroup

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
    .fileImporter(isPresented: $viewModel.isChoosingFolder, allowedContentTypes: [.folder]) { result in
      viewModel.folderChosen(try? result.get())
    }
  }

  private var scannerGroup: some View {
    VStack(spacing: Spacing.tight) {
      SectionHeading(Text("settings.scanner.heading"))
      ListRow(title: scannerTitle, subtitle: Text("settings.scanner.connection")) {
        ScannerStateChip(
          Text(viewModel.scannerStatus),
          indicator: viewModel.scannerConnection.indicator,
          placement: .inline
        )
      }
      .card()
    }
  }

  private var oneDriveGroup: some View {
    VStack(alignment: .leading, spacing: Spacing.tight) {
      SectionHeading(Text("settings.oneDrive.heading"))
      ListRow(title: Text("settings.oneDrive.folder"), subtitle: folderSubtitle) {
        Button {
          viewModel.chooseFolder()
        } label: {
          Text(viewModel.folderButtonTitle)
        }
        .buttonStyle(InlineButtonStyle())
        .accessibilityIdentifier(AccessibilityIdentifier.Settings.chooseFolder)
      }
      .card()
      if viewModel.folderFailed {
        Text("folder.failed")
          .font(Typography.supporting)
          .foregroundStyle(Theme.attention)
      }
    }
  }

  private var scannerTitle: Text {
    guard let name = viewModel.scannerName else {
      return Text("settings.scanner.none")
    }
    return Text(name)
  }

  private var folderSubtitle: Text {
    guard let pattern = viewModel.folderPattern else {
      return Text("settings.oneDrive.noFolder")
    }
    return Text(pattern)
  }
}
