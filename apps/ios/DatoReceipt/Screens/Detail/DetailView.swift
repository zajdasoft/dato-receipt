import DesignSystem
import SwiftUI

/// Screen 6 · Detail from the history (`docs/ui/mobile/Detail.dc.html`).
struct DetailView: View {
  @State private var viewModel: DetailViewModel

  init(viewModel: DetailViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        BackLink(title: Text("navigation.receipts")) {
          viewModel.back()
        }
        .accessibilityIdentifier(AccessibilityIdentifier.Detail.back)
        Spacer(minLength: Spacing.small)
        actionsMenu
      }
      .padding(.top, Spacing.screenTop)
      .padding(.horizontal, Spacing.screenEdge)

      heading
        .padding(.top, Spacing.hairline)
        .padding(.horizontal, Spacing.screenEdge)
        .padding(.bottom, Spacing.medium)

      preview
        .padding(.horizontal, Spacing.screenEdge)
      .padding(.bottom, Spacing.screenBottom)
    }
    .screenStyle()
    .alert(Text("detail.delete.title"), isPresented: $viewModel.isConfirmingDelete) {
      Button(role: .destructive) {
        Task { await viewModel.confirmDelete() }
      } label: {
        Text("detail.delete.confirm")
      }
      Button(role: .cancel) {
        viewModel.cancelDelete()
      } label: {
        Text("detail.delete.cancel")
      }
    } message: {
      Text(viewModel.deleteMessage)
    }
  }

  @ViewBuilder
  private var preview: some View {
    if let pdfFile = viewModel.pdfFile {
      PDFPreview(file: pdfFile)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .accessibilityLabel(Text("receipt.preview"))
    } else {
      ZoomablePreview(accessibilityLabel: Text("receipt.preview")) {
        ReceiptPaper()
      }
    }
  }

  private var actionsMenu: some View {
    MoreActionsMenu(accessibilityLabel: Text("detail.moreActions")) {
      Button {
        Task { await viewModel.recapture() }
      } label: {
        Label { Text(viewModel.recaptureTitle) } icon: { Image(systemName: "doc.viewfinder") }
      }
      Button {
        viewModel.editDescription()
      } label: {
        Label { Text("detail.editDescription") } icon: { Image(systemName: "pencil") }
      }
      Button(role: .destructive) {
        viewModel.requestDelete()
      } label: {
        Label { Text("detail.delete") } icon: { Image(systemName: "trash") }
      }
    }
    .accessibilityIdentifier(AccessibilityIdentifier.Detail.moreActions)
  }

  private var heading: some View {
    VStack(alignment: .leading, spacing: Spacing.hairline) {
      Text(viewModel.title)
        .font(Typography.detailTitle)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(AccessibilityIdentifier.Detail.title)
      HStack(spacing: Spacing.tight) {
        Text(viewModel.date)
          .font(Typography.metadata)
          .foregroundStyle(Theme.tertiaryText)
        if let uploadState = viewModel.uploadState {
          MetadataSeparator()
          UploadStateBadge(state: uploadState, waitsForSignIn: viewModel.waitsForSignIn)
        }
      }
      if let location = viewModel.location {
        Text(location)
          .font(Typography.caption)
          .foregroundStyle(Theme.tertiaryText)
          .accessibilityIdentifier(AccessibilityIdentifier.Detail.location)
      }
      if viewModel.waitsForSignIn {
        Button {
          Task { await viewModel.signIn() }
        } label: {
          Text("storage.signIn")
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(viewModel.storageChoice.isWorking)
        .padding(.top, Spacing.tight)
        .accessibilityIdentifier(AccessibilityIdentifier.Detail.signIn)
      }
      if viewModel.storageChoice.signInProblem {
        Text("storage.signInProblem")
          .font(Typography.supporting)
          .foregroundStyle(Theme.attention)
          .padding(.top, Spacing.tight)
      }
      if viewModel.deleteFailed {
        Text("detail.deleteFailed")
          .font(Typography.supporting)
          .foregroundStyle(Theme.attention)
          .padding(.top, Spacing.tight)
          .accessibilityIdentifier(AccessibilityIdentifier.Detail.deleteFailed)
      }
    }
  }
}
