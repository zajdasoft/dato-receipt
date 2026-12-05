import SwiftUI

/// What the dot in front of a scanner state shows.
public enum ScannerIndicator: Sendable {
  /// Connected and ready.
  case ready
  /// Looking for the scanner or busy.
  case busy
  /// Not connected.
  case off
}

/// Where a chip sits, which decides its colours.
public enum ChipPlacement: Sendable {
  /// Inside the accent scan button: plain text on the accent.
  case onAccent
  /// On its own: an outlined capsule on the surface colour.
  case onSurface
  /// Inside a card row: no capsule, the text in the state's colour.
  case inline
}

/// The small dot of a scanner state. Decorative: the text next to it says the state.
public struct StatusDot: View {
  private let indicator: ScannerIndicator
  private let placement: ChipPlacement

  public init(_ indicator: ScannerIndicator, placement: ChipPlacement = .onSurface) {
    self.indicator = indicator
    self.placement = placement
  }

  public var body: some View {
    Circle()
      .fill(fill)
      .frame(width: Size.statusDot, height: Size.statusDot)
      .accessibilityHidden(true)
  }

  private var fill: Color {
    switch (indicator, placement) {
    case (.ready, .onAccent):
      Theme.readyOnAccent
    case (.ready, .onSurface), (.ready, .inline):
      Theme.readyDot
    case (.busy, _):
      Theme.attention
    case (.off, .onAccent):
      Theme.onAccent.opacity(0.5)
    case (.off, .onSurface), (.off, .inline):
      Theme.mutedMark
    }
  }
}

/// A scanner state: a dot and a short text, e.g. "DS-80W připojen".
public struct ScannerStateChip: View {
  private let text: Text
  private let indicator: ScannerIndicator
  private let placement: ChipPlacement

  public init(_ text: Text, indicator: ScannerIndicator, placement: ChipPlacement) {
    self.text = text
    self.indicator = indicator
    self.placement = placement
  }

  public var body: some View {
    switch placement {
    case .onAccent:
      content
        .font(Typography.metadata)
        .foregroundStyle(Theme.onAccent)
    case .onSurface:
      content
        .font(Typography.chip)
        .foregroundStyle(Theme.ink)
        .padding(.vertical, Spacing.small)
        .padding(.horizontal, Spacing.medium)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().stroke(Theme.border, lineWidth: Size.borderWidth))
    case .inline:
      content
        .font(Typography.metadata.weight(.semibold))
        .foregroundStyle(inlineTextColor)
    }
  }

  private var inlineTextColor: Color {
    switch indicator {
    case .ready:
      Theme.success
    case .busy:
      Theme.attention
    case .off:
      Theme.tertiaryText
    }
  }

  private var content: some View {
    HStack(spacing: Spacing.tight) {
      StatusDot(indicator, placement: placement)
      text
        .lineLimit(1)
    }
    .accessibilityElement(children: .combine)
  }
}

#Preview("Scanner state chips") {
  VStack(spacing: Spacing.small) {
    ScannerStateChip(Text(verbatim: "Skener čeká na papír"), indicator: .ready, placement: .onSurface)
    ScannerStateChip(Text(verbatim: "Hledám skener…"), indicator: .busy, placement: .onSurface)
    ScannerStateChip(Text(verbatim: "Připojen"), indicator: .ready, placement: .inline)
    ScannerStateChip(Text(verbatim: "DS-80W připojen"), indicator: .ready, placement: .onAccent)
      .padding(Spacing.small)
      .background(Theme.accent)
  }
  .padding(Spacing.screenEdge)
  .background(Theme.background)
}
