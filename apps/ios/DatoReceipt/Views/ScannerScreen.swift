import SwiftUI

/// Screen 6 · Skener: the scanner card and the network it joins.
struct ScannerScreen: View {
  @State private var viewModel: ScannerViewModel
  private let onBack: () -> Void

  init(viewModel: ScannerViewModel, onBack: @escaping () -> Void) {
    _viewModel = State(initialValue: viewModel)
    self.onBack = onBack
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        BackLink(title: "navigation.receipts", action: onBack)
          .accessibilityIdentifier(AccessibilityIdentifier.Scanner.back)

        Text("scanner.title")
          .font(.title.weight(.bold))
          .accessibilityAddTraits(.isHeader)

        if let scanner = viewModel.scanner {
          scannerCard(scanner)
        }

        VStack(alignment: .leading, spacing: 8) {
          SectionHeading(text: Text("scanner.network.heading"))
          networkForm
        }

        Text("scanner.network.footnote")
          .font(.footnote)
          .foregroundStyle(Theme.tertiaryText)
      }
      .padding(.top, 12)
      .padding(.horizontal, Theme.screenPadding)
      .padding(.bottom, 32)
    }
    .scrollDismissesKeyboard(.interactively)
    .background(Theme.background)
    .foregroundStyle(Theme.ink)
    .toolbar(.hidden, for: .navigationBar)
    .task { await viewModel.load() }
  }

  private func scannerCard(_ scanner: ScannerInfo) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .center, spacing: 12) {
        VStack(alignment: .leading, spacing: 3) {
          Text(scanner.displayName)
            .font(.headline)
          if let powerSource = viewModel.powerSourceLabel {
            Text(powerSource)
              .font(.footnote)
              .foregroundStyle(Theme.tertiaryText)
          }
        }
        Spacer(minLength: 12)
        if let state = viewModel.stateLabel {
          HStack(spacing: 8) {
            StatusDot()
            Text(state)
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(Theme.success)
          }
        }
      }
      .accessibilityElement(children: .combine)

      HStack(alignment: .top, spacing: 10) {
        if let connection = viewModel.connectionLabel {
          ScannerFact(label: Text("scanner.connection"), value: Text(connection))
        }
        if let longestReceipt = viewModel.longestReceiptLabel {
          ScannerFact(label: Text("scanner.longestReceipt"), value: Text(longestReceipt))
        }
      }
    }
    .padding(16)
    .card()
  }

  private var networkForm: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("scanner.network.explanation")
        .font(.subheadline)
        .foregroundStyle(Theme.secondaryText)

      VStack(alignment: .leading, spacing: 6) {
        Text("scanner.network.name")
          .font(.footnote)
          .foregroundStyle(Theme.tertiaryText)
          .accessibilityHidden(true)
        TextField(text: $viewModel.networkName) {
          Text("scanner.network.name")
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .modifier(FormFieldStyle())
        .accessibilityIdentifier(AccessibilityIdentifier.Scanner.networkName)
      }

      VStack(alignment: .leading, spacing: 6) {
        Text("scanner.network.password")
          .font(.footnote)
          .foregroundStyle(Theme.tertiaryText)
          .accessibilityHidden(true)
        SecureField(text: $viewModel.password, prompt: Text("scanner.network.passwordPrompt")) {
          Text("scanner.network.password")
        }
        .textContentType(.password)
        .modifier(FormFieldStyle())
        .accessibilityIdentifier(AccessibilityIdentifier.Scanner.password)
      }

      Button {
        Task { @MainActor in
          await viewModel.joinNetwork()
        }
      } label: {
        Text("scanner.network.connect")
      }
      .buttonStyle(PrimaryButtonStyle())
      .disabled(!viewModel.canJoinNetwork)
      .accessibilityIdentifier(AccessibilityIdentifier.Scanner.connect)
    }
    .padding(16)
    .card()
  }
}

private struct ScannerFact: View {
  let label: Text
  let value: Text

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      label
        .font(.caption)
        .foregroundStyle(Theme.tertiaryText)
      value
        .font(.subheadline.weight(.medium))
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

private struct FormFieldStyle: ViewModifier {
  func body(content: Content) -> some View {
    content
      .font(.callout)
      .foregroundStyle(Theme.ink)
      .padding(.horizontal, 12)
      .frame(minHeight: Theme.minimumTapSize)
      .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.inputBorder, lineWidth: 1))
  }
}
