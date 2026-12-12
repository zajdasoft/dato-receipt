import SwiftUI

/// The colour family a state is shown in.
public enum StatusTone: Sendable {
  case inProgress
  case success
  case attention

  var foreground: Color {
    switch self {
    case .inProgress:
      Theme.inProgress
    case .success:
      Theme.success
    case .attention:
      Theme.attention
    }
  }

  var background: Color {
    switch self {
    case .inProgress:
      Theme.inProgressBackground
    case .success:
      Theme.successBackground
    case .attention:
      Theme.attentionBackground
    }
  }
}

/// A state as short coloured text; `highlighted` puts it on a tinted pill
/// (the design does so for work still running).
public struct StatusBadge: View {
  private let text: Text
  private let tone: StatusTone
  private let highlighted: Bool

  public init(_ text: Text, tone: StatusTone, highlighted: Bool = false) {
    self.text = text
    self.tone = tone
    self.highlighted = highlighted
  }

  public var body: some View {
    text
      .font(Typography.badge)
      .lineLimit(1)
      .fixedSize()
      .foregroundStyle(tone.foreground)
      .padding(.vertical, highlighted ? Spacing.hairline : 0)
      .padding(.horizontal, highlighted ? 8 : 0)
      .background(highlighted ? tone.background : .clear, in: RoundedRectangle(cornerRadius: Radius.badge))
  }
}

#Preview("Status badges") {
  VStack(alignment: .leading, spacing: Spacing.small) {
    StatusBadge(Text(verbatim: "Nahrává se…"), tone: .inProgress, highlighted: true)
    StatusBadge(Text(verbatim: "Uloženo"), tone: .success)
    StatusBadge(Text(verbatim: "Čeká na nahrání"), tone: .attention)
  }
  .padding(Spacing.screenEdge)
  .background(Theme.surface)
}
