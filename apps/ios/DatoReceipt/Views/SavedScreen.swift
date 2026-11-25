import SwiftUI

/// Screen 5 · Uloženo, in its online and offline variants.
struct SavedScreen: View {
  let viewModel: SavedViewModel
  let onScanAnother: () -> Void
  let onBackToReceipts: () -> Void

  var body: some View {
    FillingScrollView {
      VStack(spacing: 20) {
        Spacer(minLength: 0)

        VStack(spacing: 22) {
          savedMark
          VStack(spacing: 10) {
            Text(viewModel.title)
              .font(.largeTitle.weight(.bold))
              .accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier(AccessibilityIdentifier.Saved.title)
            Text(viewModel.message)
              .font(viewModel.messageTone == .attention ? Font.callout.weight(.medium) : Font.callout)
              .foregroundStyle(viewModel.messageTone == .attention ? Theme.attention : Theme.secondaryText)
              .accessibilityIdentifier(AccessibilityIdentifier.Saved.message)
          }
          .multilineTextAlignment(.center)

          receiptCard
        }

        Spacer(minLength: 0)

        VStack(spacing: 10) {
          Button(action: onScanAnother) {
            Text("common.scanAnother")
          }
          .buttonStyle(PrimaryButtonStyle())
          .accessibilityIdentifier(AccessibilityIdentifier.Saved.scanAnother)

          Button(action: onBackToReceipts) {
            Text("saved.backToReceipts")
          }
          .buttonStyle(SecondaryButtonStyle())
          .accessibilityIdentifier(AccessibilityIdentifier.Saved.backToReceipts)
        }
      }
      .padding(.top, 12)
      .padding(.horizontal, Theme.screenPadding)
      .padding(.bottom, 16)
    }
    .background(Theme.background)
    .foregroundStyle(Theme.ink)
    .toolbar(.hidden, for: .navigationBar)
  }

  private var savedMark: some View {
    ZStack {
      Circle()
        .fill(Theme.successBackground)
        .frame(width: 96, height: 96)
      Image(systemName: "checkmark")
        .font(.system(size: 40, weight: .bold))
        .foregroundStyle(Theme.success)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("saved.illustration.accessibilityLabel"))
    .accessibilityAddTraits(.isImage)
  }

  private var receiptCard: some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(viewModel.merchantName)
          .font(.callout.weight(.semibold))
        Text(viewModel.confirmationLine)
          .font(.footnote)
          .foregroundStyle(Theme.tertiaryText)
      }
      Spacer(minLength: 12)
      if let total = viewModel.total {
        Text(total)
          .font(.callout.weight(.semibold))
      }
    }
    .multilineTextAlignment(.leading)
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    .frame(maxWidth: .infinity)
    .card()
    .accessibilityElement(children: .combine)
  }
}
