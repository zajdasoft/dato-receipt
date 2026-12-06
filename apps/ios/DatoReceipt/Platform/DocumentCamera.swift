import UIKit
import VisionKit

/// The phone's camera through VisionKit's document scanner: it finds the
/// receipt's edges, straightens it, and takes several shots of a long receipt.
/// The shots are saved as JPEG files in the temporary folder.
@MainActor
final class DocumentCamera: NSObject, CameraCapture {
  /// The longest side of a saved shot, in pixels: sharp enough to read, small enough for a PDF.
  static let maximumPixelLength: CGFloat = 2400
  static let jpegQuality: CGFloat = 0.7

  private var waitingCapture: CheckedContinuation<ScannedPage?, any Error>?
  private let now: () -> Date

  init(now: @escaping () -> Date = Date.init) {
    self.now = now
  }

  func capturePhoto() async throws -> ScannedPage? {
    guard VNDocumentCameraViewController.isSupported else {
      throw DocumentCameraError.unavailable
    }
    guard let presenter = Self.topViewController() else {
      throw DocumentCameraError.nothingToPresentFrom
    }
    waitingCapture?.resume(returning: nil)
    return try await withCheckedThrowingContinuation { continuation in
      waitingCapture = continuation
      let controller = VNDocumentCameraViewController()
      controller.delegate = self
      presenter.present(controller, animated: true)
    }
  }

  private func finish(_ controller: VNDocumentCameraViewController, with result: Result<ScannedPage?, any Error>) {
    controller.dismiss(animated: true)
    waitingCapture?.resume(with: result)
    waitingCapture = nil
  }

  private func savePages(of scan: VNDocumentCameraScan) throws -> ScannedPage {
    let id = UUID()
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("Captures", isDirectory: true)
      .appendingPathComponent(id.uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var files: [URL] = []
    for index in 0..<scan.pageCount {
      let image = Self.scaledDown(scan.imageOfPage(at: index))
      guard let data = image.jpegData(compressionQuality: Self.jpegQuality) else {
        throw DocumentCameraError.imageNotSaved
      }
      let file = folder.appendingPathComponent("page-\(index + 1).jpg")
      try data.write(to: file, options: .atomic)
      files.append(file)
    }
    return ScannedPage(id: id, source: .camera, capturedAt: now(), lengthInCentimetres: nil, imageFiles: files)
  }

  private static func scaledDown(_ image: UIImage) -> UIImage {
    let pixelWidth = image.size.width * image.scale
    let pixelHeight = image.size.height * image.scale
    let factor = maximumPixelLength / max(pixelWidth, pixelHeight)
    guard factor < 1 else {
      return image
    }
    let size = CGSize(width: (pixelWidth * factor).rounded(), height: (pixelHeight * factor).rounded())
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
  }

  private static func topViewController() -> UIViewController? {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first { $0.isKeyWindow }
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}

extension DocumentCamera: @preconcurrency VNDocumentCameraViewControllerDelegate {
  func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
    finish(controller, with: Result<ScannedPage?, any Error> { try savePages(of: scan) })
  }

  func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
    finish(controller, with: .success(nil))
  }

  func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) {
    finish(controller, with: .failure(error))
  }
}

enum DocumentCameraError: Error {
  /// The device has no camera that VisionKit can use (e.g. the simulator).
  case unavailable
  case nothingToPresentFrom
  case imageNotSaved
}
