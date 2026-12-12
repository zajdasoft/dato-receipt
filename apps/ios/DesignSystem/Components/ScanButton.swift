import SwiftUI

/// The large accent button that starts a scan, with the scanner's state inside it.
/// Disabled, it turns grey and keeps showing the state (e.g. "Připravujeme").
public struct ScanButton: View {
  @Environment(\.isEnabled) private var isEnabled
  private let title: Text
  private let scannerState: Text
  private let indicator: ScannerIndicator
  private let action: () -> Void

  public init(title: Text, scannerState: Text, indicator: ScannerIndicator, action: @escaping () -> Void) {
    self.title = title
    self.scannerState = scannerState
    self.indicator = indicator
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      HStack(spacing: Spacing.medium) {
        Image(systemName: "scanner")
          .font(.system(size: 30, weight: .regular))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: Spacing.hairline) {
          title
            .font(Typography.scanButtonTitle)
          ScannerStateChip(scannerState, indicator: indicator, placement: .onAccent)
        }
        Spacer(minLength: 0)
      }
      .foregroundStyle(isEnabled ? Theme.onAccent : Theme.secondaryText)
      .padding(.vertical, Spacing.large)
      .padding(.horizontal, Spacing.screenEdge)
      .frame(maxWidth: .infinity, minHeight: Size.scanButtonHeight)
      .background(isEnabled ? Theme.accent : Theme.disabledFill, in: RoundedRectangle(cornerRadius: Radius.scanButton))
      .contentShape(RoundedRectangle(cornerRadius: Radius.scanButton))
    }
    .buttonStyle(.plain)
  }
}

#Preview("Scan button") {
  VStack(spacing: Spacing.small) {
    ScanButton(title: Text(verbatim: "Skenovat"), scannerState: Text(verbatim: "DS-80W připojen"), indicator: .ready) {}
    ScanButton(title: Text(verbatim: "Skenovat"), scannerState: Text(verbatim: "Připravujeme"), indicator: .off) {}
      .disabled(true)
  }
  .padding(Spacing.screenEdge)
  .background(Theme.background)
}
