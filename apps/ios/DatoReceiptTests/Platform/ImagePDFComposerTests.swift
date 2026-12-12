import PDFKit
import UIKit
import XCTest
@testable import DatoReceipt

@MainActor
final class ImagePDFComposerTests: XCTestCase {
  private func imageFile(width: CGFloat, height: CGFloat) throws -> URL {
    let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height)).image { context in
      context.fill(CGRect(x: 0, y: 0, width: width, height: height / 2))
    }
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).jpg")
    try XCTUnwrap(image.jpegData(compressionQuality: 0.7)).write(to: file)
    return file
  }

  func testEveryShotBecomesAPageAndTheDescriptionTheTitle() async throws {
    let page = ScannedPage(
      id: UUID(),
      source: .camera,
      capturedAt: TestData.saturdayEvening,
      lengthInCentimetres: nil,
      imageFiles: [try imageFile(width: 400, height: 1200), try imageFile(width: 400, height: 600)]
    )

    let pdf = try await ImagePDFComposer().composePDF(of: page, purchaseDescription: "Lana a karabiny")

    let document = try XCTUnwrap(PDFDocument(data: pdf))
    XCTAssertEqual(document.pageCount, 2)
    XCTAssertEqual(document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String, "Lana a karabiny")
    let firstPage = try XCTUnwrap(document.page(at: 0)).bounds(for: .mediaBox)
    XCTAssertEqual(firstPage.width, ImagePDFComposer.pageWidth, accuracy: 0.5)
    XCTAssertEqual(firstPage.height, ImagePDFComposer.pageWidth * 3, accuracy: 1)
  }

  func testACaptureWithoutImagesCannotBecomeAPDF() async {
    do {
      _ = try await ImagePDFComposer().composePDF(of: TestData.photo(), purchaseDescription: "Káva")
      XCTFail("a capture without images should throw")
    } catch {
      XCTAssertNotNil(error as? ImagePDFComposerError)
    }
  }
}
