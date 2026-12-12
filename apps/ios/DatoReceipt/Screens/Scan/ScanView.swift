import DesignSystem
import SwiftUI

/// Screen 2 · Skenování (`docs/ui/mobile/Scan.dc.html`).
struct ScanView: View {
  @State private var viewModel: ScanViewModel

  init(viewModel: ScanViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    FillingScrollView {
      VStack(spacing: Spacing.screenEdge) {
        BackLink(title: Text("scan.cancel")) {
          viewModel.cancel()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(AccessibilityIdentifier.Scan.cancel)

        Spacer(minLength: 0)
        instructions
        Spacer(minLength: 0)

        if viewModel.offersSamplePaper {
          Button {
            viewModel.feedSamplePaper()
          } label: {
            Text("scan.sampleInsert")
          }
          .buttonStyle(SecondaryButtonStyle())
          .accessibilityIdentifier(AccessibilityIdentifier.Scan.sampleInsert)
        }

        Text("scan.wifiNote")
          .font(Typography.caption)
          .foregroundStyle(Theme.tertiaryText)
          .multilineTextAlignment(.center)
      }
      .screenPadding()
    }
    .screenStyle()
    .task(id: viewModel.attempt) {
      await viewModel.waitForPaper()
    }
  }

  private var instructions: some View {
    VStack(spacing: Spacing.section) {
      ScannerIllustration(accessibilityLabel: Text("scan.illustration"))
      VStack(spacing: Spacing.small) {
        Text("scan.title")
          .font(Typography.pageTitle)
          .accessibilityAddTraits(.isHeader)
        Text("scan.message")
          .font(Typography.body)
          .foregroundStyle(Theme.secondaryText)
      }
      .multilineTextAlignment(.center)
      if let problem = viewModel.problem {
        Text(problem.message)
          .font(Typography.supporting)
          .foregroundStyle(Theme.attention)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier(AccessibilityIdentifier.Scan.scanFailed)
        Button {
          viewModel.retry()
        } label: {
          Text("scan.retry")
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityIdentifier(AccessibilityIdentifier.Scan.retry)
      } else {
        ScannerStateChip(Text(viewModel.stateText), indicator: indicator, placement: .onSurface)
          .accessibilityIdentifier(AccessibilityIdentifier.Scan.state)
      }
    }
  }

  private var indicator: ScannerIndicator {
    switch viewModel.activity {
    case .idle, .waitingForPaper:
      return .ready
    case .connecting, .scanning:
      return .busy
    }
  }
}
