import Foundation
import Observation

/// Screen 3 · Je čitelná?: the user checks the whole capture is legible.
@MainActor
@Observable
final class ReviewViewModel {
  private(set) var page: ScannedPage
  private(set) var photoFailed = false

  private let target: CaptureTarget
  private let camera: any CameraCapture
  private let navigation: any AppNavigation

  init(page: ScannedPage, target: CaptureTarget, camera: any CameraCapture, navigation: any AppNavigation) {
    self.page = page
    self.target = target
    self.camera = camera
    self.navigation = navigation
  }

  /// The captured images; empty for sample captures.
  var imageFiles: [URL] {
    page.imageFiles
  }

  /// "33 cm · přibliž prsty" for a scan, "Přibliž prsty" for a photo.
  var zoomHint: LocalizedStringResource {
    guard let centimetres = page.lengthInCentimetres else {
      return LocalizedStringResource("review.zoomHint")
    }
    return LocalizedStringResource("review.lengthAndZoomHint \(centimetres)")
  }

  var retakeTitle: LocalizedStringResource {
    switch page.source {
    case .scanner:
      LocalizedStringResource("review.rescan")
    case .camera:
      LocalizedStringResource("review.retakePhoto")
    }
  }

  func accept() {
    switch target {
    case .newReceipt:
      navigation.show(.describe(.newReceipt(page)))
    case .replacement(let id):
      navigation.show(.describe(.replacement(of: id, page: page)))
    }
  }

  func retake() async {
    switch page.source {
    case .scanner:
      navigation.replaceCurrent(with: .scan(target))
    case .camera:
      photoFailed = false
      do {
        if let newPage = try await camera.capturePhoto() {
          page = newPage
        }
      } catch {
        photoFailed = true
      }
    }
  }

  func discard() {
    navigation.goBack()
  }
}
