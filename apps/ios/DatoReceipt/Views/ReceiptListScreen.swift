import SwiftUI

/// Screen 1 · Účtenky.
struct ReceiptListScreen: View {
  @State private var viewModel: ReceiptListViewModel
  private let onOpenScanner: () -> Void
  private let onScan: () -> Void
  private let onOpenReceipt: (ReceiptOpenAction) -> Void

  init(
    viewModel: ReceiptListViewModel,
    onOpenScanner: @escaping () -> Void,
    onScan: @escaping () -> Void,
    onOpenReceipt: @escaping (ReceiptOpenAction) -> Void
  ) {
    _viewModel = State(initialValue: viewModel)
    self.onOpenScanner = onOpenScanner
    self.onScan = onScan
    self.onOpenReceipt = onOpenReceipt
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        header
          .padding(.top, 12)
          .padding(.bottom, 16)
        scanActions
        if !viewModel.toReview.isEmpty {
          toReviewSection
            .padding(.top, 26)
        }
        if !viewModel.done.isEmpty {
          doneSection
            .padding(.top, 26)
        }
      }
      .padding(.horizontal, Theme.screenPadding)
      .padding(.bottom, 32)
    }
    .background(Theme.background)
    .foregroundStyle(Theme.ink)
    .toolbar(.hidden, for: .navigationBar)
    .task { await viewModel.load() }
  }

  private var header: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .center) {
        title
        Spacer(minLength: 12)
        scannerChip
      }
      VStack(alignment: .leading, spacing: 12) {
        title
        scannerChip
      }
    }
  }

  private var title: some View {
    Text("receipts.title")
      .font(.largeTitle.weight(.bold))
      .accessibilityAddTraits(.isHeader)
  }

  @ViewBuilder
  private var scannerChip: some View {
    if let chipText = viewModel.scannerChipText {
      Button(action: onOpenScanner) {
        HStack(spacing: 8) {
          StatusDot()
          Text(chipText)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: Theme.minimumTapSize)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
        .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("receipts.scannerChip.accessibilityLabel"))
      .accessibilityValue(Text(chipText))
      .accessibilityIdentifier(AccessibilityIdentifier.Receipts.scannerChip)
    }
  }

  private var scanActions: some View {
    VStack(spacing: 10) {
      Button(action: onScan) {
        HStack(spacing: 16) {
          Image(systemName: "scanner")
            .font(.title)
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text("receipts.scanWithScanner")
              .font(.title3.weight(.semibold))
            Text("receipts.scanWithScanner.hint")
              .font(.subheadline)
              .opacity(0.9)
          }
          Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.onAccent)
        .padding(.vertical, 18)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 20))
        .contentShape(RoundedRectangle(cornerRadius: 20))
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier(AccessibilityIdentifier.Receipts.scanWithScanner)

      Button(action: onScan) {
        HStack(spacing: 10) {
          Image(systemName: "camera")
            .accessibilityHidden(true)
          Text("receipts.takePhoto")
        }
      }
      .buttonStyle(SecondaryButtonStyle())
      .accessibilityIdentifier(AccessibilityIdentifier.Receipts.takePhoto)
    }
  }

  private var toReviewSection: some View {
    VStack(alignment: .leading, spacing: 10) {
      SectionHeading(text: Text(viewModel.toReviewHeading))
      ForEach(viewModel.toReview) { row in
        Button {
          if let action = row.openAction {
            onOpenReceipt(action)
          }
        } label: {
          ReceiptQueueRow(row: row)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifier.Receipts.row(receiptId: row.id))
      }
    }
  }

  private var doneSection: some View {
    VStack(alignment: .leading, spacing: 10) {
      SectionHeading(text: Text("receipts.section.done"))
      VStack(spacing: 0) {
        ForEach(Array(viewModel.done.enumerated()), id: \.element.id) { index, row in
          if index > 0 {
            Rectangle()
              .fill(Theme.divider)
              .frame(height: 1)
          }
          DoneReceiptRow(row: row)
            .accessibilityIdentifier(AccessibilityIdentifier.Receipts.row(receiptId: row.id))
        }
      }
      .card()
    }
  }
}

private struct ReceiptQueueRow: View {
  let row: ReceiptRow

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(row.title)
          .font(.callout.weight(.semibold))
        Text(row.subtitle)
          .font(.footnote)
          .foregroundStyle(Theme.tertiaryText)
      }
      Spacer(minLength: 12)
      VStack(alignment: .trailing, spacing: 5) {
        if let amount = row.amount {
          Text(amount)
            .font(.callout.weight(.semibold))
        }
        StatusBadge(status: row.status)
      }
    }
    .foregroundStyle(Theme.ink)
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    .frame(minHeight: Theme.minimumTapSize)
    .card(borderColor: row.status == .needsReview ? Theme.attentionBorder : Theme.border)
    .contentShape(RoundedRectangle(cornerRadius: 16))
    .accessibilityElement(children: .combine)
  }
}

private struct DoneReceiptRow: View {
  let row: ReceiptRow

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .center, spacing: 12) {
        identity
        Spacer(minLength: 12)
        VStack(alignment: .trailing, spacing: 5) {
          amount
          status
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
      }
      VStack(alignment: .leading, spacing: 5) {
        identity
        amount
        status
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    .accessibilityElement(children: .combine)
  }

  private var identity: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(row.title)
        .font(.subheadline.weight(.medium))
      Text(row.subtitle)
        .font(.footnote)
        .foregroundStyle(Theme.tertiaryText)
    }
  }

  @ViewBuilder
  private var amount: some View {
    if let amount = row.amount {
      Text(amount)
        .font(.subheadline.weight(.medium))
    }
  }

  private var status: some View {
    Text(row.status.label)
      .font(.caption.weight(.semibold))
      .foregroundStyle(Theme.toneForeground(row.status.tone))
  }
}
