import Foundation

/// Stands in for the PDF composer: returns a placeholder instead of a real PDF.
@MainActor
final class SamplePDFComposer: PDFComposer {
  func composePDF(of page: ScannedPage, purchaseDescription: String) async throws -> Data {
    Data(purchaseDescription.utf8)
  }
}
