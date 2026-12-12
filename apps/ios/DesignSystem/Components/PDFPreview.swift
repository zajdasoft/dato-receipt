import PDFKit
import SwiftUI

/// A stored PDF in the preview well: pages one under another, pinch to zoom
/// (PDFKit's own scrolling and zooming).
public struct PDFPreview: UIViewRepresentable {
  private let file: URL

  public init(file: URL) {
    self.file = file
  }

  public func makeUIView(context: Context) -> PDFView {
    let view = PDFView()
    view.autoScales = true
    view.displayMode = .singlePageContinuous
    view.displayDirection = .vertical
    view.backgroundColor = Palette.previewBackground.uiColor
    view.document = PDFDocument(url: file)
    return view
  }

  public func updateUIView(_ view: PDFView, context: Context) {
    if view.document?.documentURL != file {
      view.document = PDFDocument(url: file)
    }
  }
}
