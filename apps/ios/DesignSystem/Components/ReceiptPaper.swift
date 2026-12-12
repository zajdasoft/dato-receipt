import SwiftUI

/// A drawing of a printed receipt, standing in for the scan image until real
/// scans exist. It scales with the width it is given.
public struct ReceiptPaper: View {
  public init() {}

  public var body: some View {
    Canvas { context, size in
      let unit = size.width / PrintedBar.designWidth
      for bar in PrintedBar.all {
        let contentWidth = size.width - 2 * PrintedBar.margin * unit
        let width = contentWidth * bar.widthFraction
        let x: CGFloat
        switch bar.alignment {
        case .leading:
          x = PrintedBar.margin * unit
        case .center:
          x = (size.width - width) / 2
        case .trailing:
          x = size.width - PrintedBar.margin * unit - width
        }
        let rect = CGRect(x: x, y: bar.top * unit, width: width, height: bar.height * unit)
        context.fill(Path(rect), with: .color(bar.isInk ? Theme.paperInk : Theme.paperMark))
      }
    }
    .aspectRatio(PrintedBar.designWidth / PrintedBar.designHeight, contentMode: .fit)
    .background(Theme.paper)
    .shadow(radius: 1.5, y: 1)
  }
}

/// One printed line of the drawing, in the design's 230 pt wide coordinates.
private struct PrintedBar {
  enum Alignment {
    case leading
    case center
    case trailing
  }

  let widthFraction: CGFloat
  let height: CGFloat
  let top: CGFloat
  let alignment: Alignment
  let isInk: Bool

  static let designWidth: CGFloat = 230
  static let designHeight: CGFloat = 600
  static let margin: CGFloat = 18

  static let all: [PrintedBar] = {
    var bars = [
      PrintedBar(widthFraction: 0.6, height: 18, top: 22, alignment: .center, isInk: true),
      PrintedBar(widthFraction: 0.8, height: 5, top: 49, alignment: .center, isInk: false),
      PrintedBar(widthFraction: 0.55, height: 5, top: 63, alignment: .center, isInk: false),
    ]
    let itemWidths: [CGFloat] = [1, 0.7, 1, 0.8, 1, 0.65, 1, 0.75]
    for (index, widthFraction) in itemWidths.enumerated() {
      bars.append(
        PrintedBar(widthFraction: widthFraction, height: 5, top: 100 + CGFloat(index) * 14, alignment: .leading, isInk: false)
      )
    }
    bars.append(PrintedBar(widthFraction: 0.45, height: 9, top: 228, alignment: .trailing, isInk: true))
    bars.append(PrintedBar(widthFraction: 0.7, height: 5, top: 251, alignment: .leading, isInk: false))
    bars.append(PrintedBar(widthFraction: 1, height: 5, top: 265, alignment: .leading, isInk: false))
    return bars
  }()
}

/// The small paper icon at the start of a history row.
public struct ReceiptThumbnail: View {
  public init() {}

  public var body: some View {
    VStack(alignment: .leading, spacing: Spacing.hairline) {
      Rectangle().fill(Theme.paperInk).frame(height: 3).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 7)
      Rectangle().fill(Theme.paperMark).frame(height: 2)
      Rectangle().fill(Theme.paperMark).frame(height: 2)
      Rectangle().fill(Theme.paperMark).frame(height: 2)
        .padding(.trailing, 10)
      Spacer(minLength: 0)
    }
    .padding(.vertical, 5)
    .padding(.horizontal, 4)
    .frame(width: Size.thumbnailWidth, height: Size.thumbnailHeight)
    .background(Theme.paper, in: RoundedRectangle(cornerRadius: Radius.thumbnail))
    .overlay(RoundedRectangle(cornerRadius: Radius.thumbnail).stroke(Theme.paperEdge, lineWidth: Size.borderWidth))
    .accessibilityHidden(true)
  }
}

#Preview("Receipt paper") {
  HStack(alignment: .top, spacing: Spacing.screenEdge) {
    ReceiptPaper().frame(width: 160)
    ReceiptThumbnail()
  }
  .padding(Spacing.screenEdge)
  .background(Theme.previewBackground)
}
