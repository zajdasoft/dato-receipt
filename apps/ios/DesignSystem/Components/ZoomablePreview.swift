import SwiftUI

/// The well a scan is shown in: the content fills two thirds of the width,
/// scrolls when it is longer than the well, and zooms with a pinch (1–4×).
public struct ZoomablePreview<Content: View>: View {
  private let accessibilityLabel: Text
  private let content: Content
  @State private var settledZoom: CGFloat = 1
  @GestureState private var pinch: CGFloat = 1

  public init(accessibilityLabel: Text, @ViewBuilder content: () -> Content) {
    self.accessibilityLabel = accessibilityLabel
    self.content = content()
  }

  public var body: some View {
    GeometryReader { proxy in
      ScrollView([.vertical, .horizontal], showsIndicators: false) {
        content
          .frame(width: proxy.size.width * Self.contentWidthFraction * zoom)
          .padding(.vertical, Spacing.large)
          .frame(minWidth: proxy.size.width)
      }
    }
    .background(Theme.previewBackground)
    .clipShape(RoundedRectangle(cornerRadius: Radius.card))
    .gesture(
      MagnifyGesture()
        .updating($pinch) { value, state, _ in
          state = value.magnification
        }
        .onEnded { value in
          settledZoom = Self.clamped(settledZoom * value.magnification)
        }
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityAddTraits(.isImage)
  }

  private var zoom: CGFloat {
    Self.clamped(settledZoom * pinch)
  }

  private static var contentWidthFraction: CGFloat { 0.66 }

  private static func clamped(_ zoom: CGFloat) -> CGFloat {
    min(max(zoom, 1), 4)
  }
}

#Preview("Zoomable preview") {
  ZoomablePreview(accessibilityLabel: Text(verbatim: "Náhled naskenované účtenky")) {
    ReceiptPaper()
  }
  .padding(Spacing.screenEdge)
  .background(Theme.background)
}
