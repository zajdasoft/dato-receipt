import DesignSystem
import SwiftUI

/// Screen 1 · Účtenky (`docs/ui/mobile/Main.dc.html`).
struct ReceiptsView: View {
  @State private var viewModel: ReceiptsViewModel

  init(viewModel: ReceiptsViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        header
        captureButtons
          .padding(.top, Spacing.large)
        history
          .padding(.top, Spacing.section)
      }
      .screenPadding()
    }
    .screenStyle()
    .task {
      await viewModel.keepUploadsFresh()
    }
    .task {
      await viewModel.keepScannerStatusFresh()
    }
  }

  private var header: some View {
    HStack {
      Text("receipts.title")
        .font(Typography.screenTitle)
        .accessibilityAddTraits(.isHeader)
      Spacer(minLength: Spacing.small)
      RoundIconButton(systemImage: "gearshape", accessibilityLabel: Text("settings.title")) {
        viewModel.openSettings()
      }
      .accessibilityIdentifier(AccessibilityIdentifier.Receipts.settings)
    }
  }

  private var captureButtons: some View {
    VStack(spacing: Spacing.small) {
      ScanButton(
        title: Text("receipts.scan"),
        scannerState: Text(viewModel.scannerState),
        indicator: viewModel.scannerConnection.indicator
      ) {
        viewModel.scan()
      }
      .disabled(!viewModel.canScan)
      .accessibilityIdentifier(AccessibilityIdentifier.Receipts.scan)

      Button {
        Task { await viewModel.takePhoto() }
      } label: {
        Label {
          Text("receipts.takePhoto")
        } icon: {
          Image(systemName: "camera")
        }
      }
      .buttonStyle(SecondaryButtonStyle())
      .accessibilityIdentifier(AccessibilityIdentifier.Receipts.takePhoto)

      if viewModel.photoFailed {
        Text("photo.failed")
          .font(Typography.caption)
          .foregroundStyle(Theme.attention)
          .accessibilityIdentifier(AccessibilityIdentifier.Receipts.photoFailed)
      }
    }
  }

  private var history: some View {
    VStack(alignment: .leading, spacing: Spacing.small) {
      SectionHeading(Text("receipts.history"))
      if viewModel.rows.isEmpty {
        Text("receipts.empty")
          .font(Typography.supporting)
          .foregroundStyle(Theme.secondaryText)
      } else {
        VStack(spacing: 0) {
          ForEach(viewModel.rows) { row in
            if row.id != viewModel.rows.first?.id {
              CardDivider()
            }
            historyRow(row)
          }
        }
        .card()
      }
    }
  }

  private func historyRow(_ row: ReceiptsViewModel.Row) -> some View {
    Button {
      viewModel.openReceipt(id: row.id)
    } label: {
      ListRow(title: Text(row.title), subtitle: Text(row.date)) {
        ReceiptThumbnail()
      } trailing: {
        UploadStateBadge(state: row.uploadState)
      }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(AccessibilityIdentifier.Receipts.row(receiptId: row.id.uuidString))
  }
}
