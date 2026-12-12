import Foundation

/// Turns a captured page and its description into the PDF that is stored.
@MainActor
protocol PDFComposer: AnyObject {
  func composePDF(of page: ScannedPage, purchaseDescription: String) async throws -> Data
}
