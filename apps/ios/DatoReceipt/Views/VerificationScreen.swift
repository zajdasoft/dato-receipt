import SwiftUI

/// Screen 4 · Kontrola. Potvrdit stays disabled until every doubtful field is reviewed.
struct VerificationScreen: View {
  @State private var viewModel: VerificationViewModel
  private let onLater: () -> Void
  private let onConfirmed: (SavedReceipt) -> Void

  init(
    viewModel: VerificationViewModel,
    onLater: @escaping () -> Void,
    onConfirmed: @escaping (SavedReceipt) -> Void
  ) {
    _viewModel = State(initialValue: viewModel)
    self.onLater = onLater
    self.onConfirmed = onConfirmed
  }

  var body: some View {
    VStack(spacing: 0) {
      topBar
        .padding(.top, 12)
        .padding(.horizontal, Theme.screenPadding)
        .padding(.bottom, 12)
      if let receipt = viewModel.receipt {
        ScrollView {
          content(for: receipt)
            .padding(.horizontal, Theme.screenPadding)
            .padding(.bottom, 16)
        }
      } else {
        Spacer()
        ProgressView()
        Spacer()
      }
    }
    .safeAreaInset(edge: .bottom) { confirmBar }
    .background(Theme.background)
    .foregroundStyle(Theme.ink)
    .toolbar(.hidden, for: .navigationBar)
    .task { await viewModel.load() }
  }

  private var topBar: some View {
    HStack {
      BackLink(title: "verification.later", action: onLater)
        .accessibilityIdentifier(AccessibilityIdentifier.Verification.later)
      Spacer(minLength: 12)
      Button {} label: {
        HStack(spacing: 8) {
          Image(systemName: "doc.text")
            .accessibilityHidden(true)
          Text("verification.fullScan")
            .font(.subheadline.weight(.medium))
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .frame(minHeight: Theme.minimumTapSize)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
        .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier(AccessibilityIdentifier.Verification.fullScan)
    }
  }

  private func content(for receipt: ReceiptDetail) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 4) {
        Text(receipt.merchantName)
          .font(.title2.weight(.bold))
          .accessibilityAddTraits(.isHeader)
        if let companyLine = viewModel.companyLine {
          Text(companyLine)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(receipt.isCompanyVerified ? Theme.success : Theme.secondaryText)
        }
      }
      .padding(.bottom, 8)

      HStack(spacing: 10) {
        FactCard(label: Text("verification.date"), value: Text(ReceiptFormatting.dateAndTime(receipt.issuedAt)))
        FactCard(label: Text("verification.payment"), value: Text(receipt.paymentMethod.label))
      }

      VStack(spacing: 0) {
        ForEach(Array(receipt.lineItems.enumerated()), id: \.element.id) { index, item in
          if index > 0 {
            Rectangle()
              .fill(Theme.divider)
              .frame(height: 1)
          }
          lineItemRow(item)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 14))
      .card(cornerRadius: 14)

      totals(for: receipt)
    }
  }

  @ViewBuilder
  private func lineItemRow(_ item: LineItem) -> some View {
    if let doubt = viewModel.pendingDoubt(for: .lineItem(item.id)) {
      Button {
        viewModel.markReviewed(.lineItem(item.id))
      } label: {
        VStack(alignment: .leading, spacing: 6) {
          lineItemLine(item)
          Text(doubt.reason.message)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.attention)
            .multilineTextAlignment(.leading)
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: Theme.minimumTapSize, alignment: .leading)
        .background(Theme.attentionBackground)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier(AccessibilityIdentifier.Verification.doubtfulField(lineItemId: item.id))
    } else {
      lineItemLine(item)
        .padding(.vertical, 11)
        .padding(.horizontal, 14)
        .accessibilityElement(children: .combine)
    }
  }

  private func lineItemLine(_ item: LineItem) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Text(viewModel.itemTitle(item))
      Spacer(minLength: 8)
      Text(ReceiptFormatting.amount(item.total))
        .fontWeight(.medium)
    }
    .font(.subheadline)
    .foregroundStyle(Theme.ink)
  }

  private func totals(for receipt: ReceiptDetail) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      ForEach(receipt.vatBreakdown) { breakdown in
        HStack {
          Text(LocalizedStringResource("verification.vat.base \(breakdown.ratePercent)"))
          Spacer()
          Text(ReceiptFormatting.amount(breakdown.base))
        }
        .accessibilityElement(children: .combine)
        HStack {
          Text(LocalizedStringResource("verification.vat.amount \(breakdown.ratePercent)"))
          Spacer()
          Text(ReceiptFormatting.amount(breakdown.vat))
        }
        .accessibilityElement(children: .combine)
      }
      .font(.footnote)
      .foregroundStyle(Theme.secondaryText)

      Rectangle()
        .fill(Theme.divider)
        .frame(height: 1)
        .padding(.top, 2)

      HStack(alignment: .firstTextBaseline) {
        Text("verification.total")
          .font(.subheadline.weight(.semibold))
        Spacer()
        Text(ReceiptFormatting.currency(receipt.total))
          .font(.title2.weight(.bold))
      }
      .accessibilityElement(children: .combine)

      if receipt.totalsMatch {
        Text("check.totalsMatch")
          .font(.footnote.weight(.medium))
          .foregroundStyle(Theme.success)
      }
    }
    .padding(.vertical, 12)
    .padding(.horizontal, 14)
    .card(cornerRadius: 14)
  }

  private var confirmBar: some View {
    VStack(spacing: 8) {
      Button {
        Task { @MainActor in
          if let saved = await viewModel.confirm() {
            onConfirmed(saved)
          }
        }
      } label: {
        Text("verification.confirm")
      }
      .buttonStyle(PrimaryButtonStyle())
      .disabled(!viewModel.canConfirm)
      .accessibilityIdentifier(AccessibilityIdentifier.Verification.confirm)

      if viewModel.receipt != nil && !viewModel.pendingDoubtfulFields.isEmpty {
        Text(viewModel.remainingFieldsHint)
          .font(.footnote)
          .foregroundStyle(Theme.tertiaryText)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier(AccessibilityIdentifier.Verification.remainingHint)
      }
    }
    .padding(.top, 14)
    .padding(.horizontal, Theme.screenPadding)
    .padding(.bottom, 12)
    .background(Theme.background)
    .overlay(alignment: .top) {
      Rectangle()
        .fill(Theme.bottomBarBorder)
        .frame(height: 1)
    }
  }
}

private struct FactCard: View {
  let label: Text
  let value: Text

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      label
        .font(.caption)
        .foregroundStyle(Theme.tertiaryText)
      value
        .font(.callout.weight(.semibold))
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.vertical, 12)
    .padding(.horizontal, 14)
    .card(cornerRadius: 14)
    .accessibilityElement(children: .combine)
  }
}
