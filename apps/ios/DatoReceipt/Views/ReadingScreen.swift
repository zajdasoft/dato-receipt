import SwiftUI

/// Screen 3 · Čtení účtenky. A calm step list instead of a spinner.
struct ReadingScreen: View {
  @State private var viewModel: ReadingViewModel
  private let onBack: () -> Void
  private let onReview: (String) -> Void
  private let onScanAnother: () -> Void

  init(
    viewModel: ReadingViewModel,
    onBack: @escaping () -> Void,
    onReview: @escaping (String) -> Void,
    onScanAnother: @escaping () -> Void
  ) {
    _viewModel = State(initialValue: viewModel)
    self.onBack = onBack
    self.onReview = onReview
    self.onScanAnother = onScanAnother
  }

  var body: some View {
    FillingScrollView {
      VStack(alignment: .leading, spacing: 22) {
        BackLink(title: "navigation.receipts", action: onBack)
          .accessibilityIdentifier(AccessibilityIdentifier.Reading.back)

        HStack(alignment: .center, spacing: 16) {
          ReceiptThumbnail()
          VStack(alignment: .leading, spacing: 6) {
            Text("reading.title")
              .font(.title.weight(.bold))
              .accessibilityAddTraits(.isHeader)
            Text("reading.message")
              .font(.callout)
              .foregroundStyle(Theme.secondaryText)
          }
        }

        stepList

        Spacer(minLength: 0)

        VStack(spacing: 10) {
          Button {
            if let receiptId = viewModel.receiptId {
              onReview(receiptId)
            }
          } label: {
            Text("reading.toReview")
          }
          .buttonStyle(PrimaryButtonStyle())
          .disabled(viewModel.receiptId == nil)
          .accessibilityIdentifier(AccessibilityIdentifier.Reading.toReview)

          Button(action: onScanAnother) {
            Text("common.scanAnother")
          }
          .buttonStyle(SecondaryButtonStyle())
          .accessibilityIdentifier(AccessibilityIdentifier.Reading.scanAnother)
        }
      }
      .padding(.top, 12)
      .padding(.horizontal, Theme.screenPadding)
      .padding(.bottom, 16)
    }
    .background(Theme.background)
    .foregroundStyle(Theme.ink)
    .toolbar(.hidden, for: .navigationBar)
    .task { await viewModel.load() }
  }

  private var stepList: some View {
    VStack(spacing: 0) {
      ForEach(Array(viewModel.steps.enumerated()), id: \.element.id) { index, step in
        if index > 0 {
          Rectangle()
            .fill(Theme.divider)
            .frame(height: 1)
        }
        ReadingStepView(step: step)
      }
    }
    .card()
  }
}

private struct ReadingStepView: View {
  let step: ReadingStepRow

  var body: some View {
    HStack(spacing: 12) {
      icon
        .font(.title3.weight(.semibold))
        .frame(width: 24, height: 24)
        .accessibilityLabel(Text(step.state.label))
      Text(step.title)
        .font(step.state == .inProgress ? Font.callout.weight(.semibold) : Font.callout)
        .foregroundStyle(step.state == .waiting ? Theme.tertiaryText : Theme.ink)
      Spacer(minLength: 0)
    }
    .padding(.vertical, 15)
    .padding(.horizontal, 16)
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private var icon: some View {
    switch step.state {
    case .done:
      Image(systemName: "checkmark")
        .foregroundStyle(Theme.success)
    case .inProgress:
      Image(systemName: "circle.dashed")
        .foregroundStyle(Theme.inProgress)
    case .waiting:
      Image(systemName: "circle")
        .foregroundStyle(Theme.mutedMark)
    }
  }
}

/// A small drawing of a receipt. Decorative.
private struct ReceiptThumbnail: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      line(height: 8, widthRatio: 0.7, color: Theme.ink)
      line(height: 4, widthRatio: 1, color: Theme.paperLine)
      line(height: 4, widthRatio: 0.8, color: Theme.paperLine)
      line(height: 4, widthRatio: 1, color: Theme.paperLine)
      line(height: 4, widthRatio: 0.6, color: Theme.paperLine)
      line(height: 4, widthRatio: 1, color: Theme.paperLine)
      HStack {
        Spacer(minLength: 0)
        line(height: 6, widthRatio: 0.5, color: Theme.ink)
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 12)
    .padding(.horizontal, 10)
    .frame(width: 84, height: 132)
    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.inputBorder, lineWidth: 1))
    .accessibilityHidden(true)
  }

  private func line(height: CGFloat, widthRatio: CGFloat, color: Color) -> some View {
    RoundedRectangle(cornerRadius: 2)
      .fill(color)
      .frame(width: 64 * widthRatio, height: height)
  }
}
