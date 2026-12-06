import UIKit

/// Puts each captured image on a page of its own, A4 wide with the image's
/// proportions, and writes the description into the PDF's title.
@MainActor
final class ImagePDFComposer: PDFComposer {
  /// A4 width in PDF points.
  static let pageWidth: CGFloat = 595

  func composePDF(of page: ScannedPage, purchaseDescription: String) async throws -> Data {
    let images = page.imageFiles.compactMap { UIImage(contentsOfFile: $0.path) }
    guard !images.isEmpty, images.count == page.imageFiles.count else {
      throw ImagePDFComposerError.imagesMissing
    }
    let format = UIGraphicsPDFRendererFormat()
    format.documentInfo = [
      kCGPDFContextTitle as String: purchaseDescription,
      kCGPDFContextCreator as String: "Dato Účtenky",
    ]
    let firstBounds = Self.pageBounds(for: images[0])
    let renderer = UIGraphicsPDFRenderer(bounds: firstBounds, format: format)
    return renderer.pdfData { context in
      for image in images {
        let bounds = Self.pageBounds(for: image)
        context.beginPage(withBounds: bounds, pageInfo: [:])
        image.draw(in: bounds)
      }
    }
  }

  private static func pageBounds(for image: UIImage) -> CGRect {
    let aspect = image.size.height / max(image.size.width, 1)
    return CGRect(x: 0, y: 0, width: pageWidth, height: (pageWidth * aspect).rounded())
  }
}

enum ImagePDFComposerError: Error {
  /// A capture without images (a sample) or with an image file that is gone.
  case imagesMissing
}
