import SwiftUI

/// A receipt going into the scanner's slot (the Skenování screen).
public struct ScannerIllustration: View {
  private let accessibilityLabel: Text

  public init(accessibilityLabel: Text) {
    self.accessibilityLabel = accessibilityLabel
  }

  public var body: some View {
    ZStack(alignment: .top) {
      RoundedRectangle(cornerRadius: 12)
        .fill(Theme.surface)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.inputBorder, lineWidth: 2))
        .frame(width: 160, height: 50)
        .offset(y: 96)
      Capsule()
        .fill(Theme.ink)
        .frame(width: 120, height: 6)
        .offset(y: 96)
      RoundedRectangle(cornerRadius: 3)
        .fill(Theme.surface)
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.ink, lineWidth: 2))
        .overlay(alignment: .topLeading) {
          VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(Self.lineWidths.enumerated()), id: \.offset) { _, width in
              Capsule()
                .fill(Theme.mutedMark)
                .frame(width: width, height: 3)
            }
          }
          .padding(.top, 17)
          .padding(.leading, 12)
        }
        .frame(width: 76, height: 92)
        .offset(y: 14)
      Circle()
        .fill(Theme.readyDot)
        .frame(width: 10, height: 10)
        .offset(x: 60, y: 116)
    }
    .frame(width: 200, height: 170, alignment: .top)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityAddTraits(.isImage)
  }

  private static var lineWidths: [CGFloat] { [52, 40, 52, 30, 52] }
}

#Preview("Scanner illustration") {
  ScannerIllustration(accessibilityLabel: Text(verbatim: "Účtenka zasouvaná do skeneru"))
    .padding(Spacing.screenEdge)
    .background(Theme.background)
}
