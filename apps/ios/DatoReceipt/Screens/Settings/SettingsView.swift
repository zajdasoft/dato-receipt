import DesignSystem
import SwiftUI

/// Screen 7 · Nastavení (`docs/ui/mobile/Settings.dc.html`).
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
        Button {
          viewModel.connectAnotherScanner()
        } label: {
          HStack {
            Text("settings.scanner.connectAnother")
              .font(Typography.callout)
            Spacer(minLength: Spacing.small)
            DisclosureChevron()
          }
          .padding(.horizontal, Spacing.medium)
          .frame(minHeight: Size.secondaryButtonHeight)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
      .card()
    }
  }

  private var oneDriveGroup: some View {
    VStack(spacing: Spacing.tight) {
      SectionHeading(Text("settings.oneDrive.heading"))
      VStack(spacing: 0) {
        ListRow(title: Text("settings.oneDrive.account"), subtitle: accountSubtitle) {
          if viewModel.accountName != nil {
            Button {
              viewModel.signOut()
            } label: {
              Text("settings.oneDrive.signOut")
            }
            .buttonStyle(InlineButtonStyle())
          }
        }
        CardDivider()
        ListRow(title: Text("settings.oneDrive.folder"), subtitle: Text(viewModel.folderPattern)) {
          DisclosureChevron()
        }
      }
      .card()
    }
  }

  private var scannerTitle: Text {
    guard let name = viewModel.scannerName else {
      return Text("settings.scanner.none")
    }
    return Text(name)
  }

  private var accountSubtitle: Text {
    guard let name = viewModel.accountName else {
      return Text("settings.oneDrive.notSignedIn")
    }
    return Text(name)
  }
}
