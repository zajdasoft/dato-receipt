import DesignSystem
import SwiftUI

/// Screen 3 · Je čitelná? (`docs/ui/mobile/Review.dc.html`).
struct ReviewView: View {
  @State private var viewModel: ReviewViewModel

  init(viewModel: ReviewViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        BackLink(title: Text("review.discard")) {
          viewModel.discard()
        }
        .accessibilityIdentifier(AccessibilityIdentifier.Review.discard)
        Spacer(minLength: Spacing.small)
        Text(viewModel.zoomHint)
          .font(Typography.metadata)
          .foregroundStyle(Theme.tertiaryText)
      }
      .padding(.top, Spacing.screenTop)
      .padding(.horizontal, Spacing.screenEdge)

      ZoomablePreview(accessibilityLabel: Text("receipt.preview")) {
        if viewModel.imageFiles.isEmpty {
          ReceiptPaper()
        } else {
          CapturedPages(imageFiles: viewModel.imageFiles)
        }
      }
      .accessibilityIdentifier(AccessibilityIdentifier.Review.preview)
      .padding(.top, Spacing.small)
      .padding(.horizontal, Spacing.screenEdge)

      decision
        .padding(.top, Spacing.large)
        .padding(.horizontal, Spacing.screenEdge)
        .padding(.bottom, Spacing.screenBottom)
    }
    .screenStyle()
  }

  private var decision: some View {
    VStack(spacing: Spacing.small) {
      Text("review.question")
        .font(Typography.emphasizedBody)
        .multilineTextAlignment(.center)
        .padding(.bottom, Spacing.hairline)
      if viewModel.photoFailed {
        Text("photo.failed")
          .font(Typography.caption)
          .foregroundStyle(Theme.attention)
          .multilineTextAlignment(.center)
      }
      Button {
        viewModel.accept()
      } label: {
        Text("review.accept")
      }
      .buttonStyle(PrimaryButtonStyle())
      .accessibilityIdentifier(AccessibilityIdentifier.Review.accept)

      Button {
        Task { await viewModel.retake() }
      } label: {
        Text(viewModel.retakeTitle)
      }
      .buttonStyle(SecondaryButtonStyle())
      .accessibilityIdentifier(AccessibilityIdentifier.Review.retake)
    }
  }
}
