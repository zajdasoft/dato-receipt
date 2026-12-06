import Foundation
import Observation

/// Screen 1 · Účtenky: the history, scanning, taking a photo, settings.
@MainActor
@Observable
final class ReceiptsViewModel {
  struct Row: Identifiable, Equatable {
    let id: Receipt.ID
    let title: String
    let date: String
    let uploadState: UploadState
  }

  private(set) var photoFailed = false

  private let library: ReceiptLibrary
  private let scanner: any ScannerService
  private let camera: any CameraCapture
  private let navigation: any AppNavigation
  private let dateFormatter: ReceiptDateFormatter

  init(
    library: ReceiptLibrary,
    scanner: any ScannerService,
    camera: any CameraCapture,
    navigation: any AppNavigation,
    dateFormatter: ReceiptDateFormatter
  ) {
    self.library = library
    self.scanner = scanner
    self.camera = camera
    self.navigation = navigation
    self.dateFormatter = dateFormatter
  }

  var rows: [Row] {
    library.receipts.map { receipt in
      Row(
        id: receipt.id,
        title: receipt.purchaseDescription,
        date: dateFormatter.text(for: receipt.createdAt),
        uploadState: receipt.uploadState
      )
    }
  }

  var scannerConnection: ScannerConnection {
    scanner.connection
  }

  /// "DS-80W připojen", shown inside the scan button.
  var scannerState: LocalizedStringResource {
    switch scanner.connection {
    case .connected:
      guard let device = scanner.device else {
        return LocalizedStringResource("receipts.scanner.notConnected")
      }
      return LocalizedStringResource("receipts.scanner.connected \(device.model)")
    case .searching:
      return LocalizedStringResource("receipts.scanner.searching")
    case .notConnected:
      return LocalizedStringResource("receipts.scanner.notConnected")
    case .notYetSupported:
      return LocalizedStringResource("receipts.scanner.notYetSupported")
    }
  }

  /// The scan button is disabled while the build cannot talk to the scanner.
  var canScan: Bool {
    scanner.connection != .notYetSupported
  }

  /// Asks the remote store about pending uploads every few seconds while the list shows.
  func keepUploadsFresh() async {
    while !Task.isCancelled {
      await library.refreshUploads()
      try? await Task.sleep(for: .seconds(3))
    }
  }

  /// Asks every few seconds whether the scanner answers, while the list shows.
  func keepScannerStatusFresh() async {
    while !Task.isCancelled {
      await scanner.checkConnection()
      try? await Task.sleep(for: .seconds(5))
    }
  }

  func scan() {
    guard canScan else {
      return
    }
    navigation.show(.scan(.newReceipt))
  }

  func takePhoto() async {
    photoFailed = false
    do {
      guard let page = try await camera.capturePhoto() else {
        return
      }
      navigation.show(.review(page, .newReceipt))
    } catch {
      photoFailed = true
    }
  }

  func openReceipt(id: Receipt.ID) {
    navigation.show(.detail(id))
  }

  func openSettings() {
    navigation.show(.settings)
  }
}
