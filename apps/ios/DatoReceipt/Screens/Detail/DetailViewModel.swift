import Foundation
import Observation

/// Screen 6 · Detail: one receipt from the history and what can be done with it.
/// Odstranit asks first, then deletes on the phone and on the remote store.
@MainActor
@Observable
final class DetailViewModel {
  var isConfirmingDelete = false
  private(set) var deleteFailed = false
  private(set) var photoFailed = false

  private let receiptId: Receipt.ID
  private let library: ReceiptLibrary
  private let scanner: any ScannerService
  private let camera: any CameraCapture
  private let navigation: any AppNavigation
  private let dateFormatter: ReceiptDateFormatter

  init(
    receiptId: Receipt.ID,
    library: ReceiptLibrary,
    scanner: any ScannerService,
    camera: any CameraCapture,
    navigation: any AppNavigation,
    dateFormatter: ReceiptDateFormatter
  ) {
    self.receiptId = receiptId
    self.library = library
    self.scanner = scanner
    self.camera = camera
    self.navigation = navigation
    self.dateFormatter = dateFormatter
  }

  /// "Naskenovat znovu", or "Vyfotit znovu" while the build cannot scan.
  var recaptureTitle: LocalizedStringResource {
    scanner.connection == .notYetSupported
      ? LocalizedStringResource("detail.retakePhoto")
      : LocalizedStringResource("detail.rescan")
  }

  /// `nil` once the receipt is gone.
  var receipt: Receipt? {
    library.receipt(id: receiptId)
  }

  var title: String {
    receipt?.purchaseDescription ?? ""
  }

  var date: String {
    receipt.map { dateFormatter.text(for: $0.createdAt) } ?? ""
  }

  /// The receipt's PDF on the phone, if there is one.
  var pdfFile: URL? {
    library.pdfFile(of: receiptId)
  }

  var uploadState: UploadState? {
    receipt?.uploadState
  }

  /// "OneDrive › Accounting › 2026 › invoices › 12 › accepted": where the PDF is stored.
  var location: LocalizedStringResource? {
    guard let receipt else {
      return nil
    }
    let storageName = library.provider(of: receipt).map { String(localized: $0.name) }
    return receipt.remoteFile.folderLabel(storageName: storageName)
  }

  func recapture() async {
    guard scanner.connection == .notYetSupported else {
      navigation.show(.scan(.replacement(of: receiptId)))
      return
    }
    photoFailed = false
    do {
      if let page = try await camera.capturePhoto() {
        navigation.show(.review(page, .replacement(of: receiptId)))
      }
    } catch {
      photoFailed = true
    }
  }

  func editDescription() {
    navigation.show(.describe(.correction(of: receiptId)))
  }

  func requestDelete() {
    deleteFailed = false
    isConfirmingDelete = true
  }

  func cancelDelete() {
    isConfirmingDelete = false
  }

  func confirmDelete() async {
    isConfirmingDelete = false
    do {
      try await library.delete(id: receiptId)
      navigation.goBack()
    } catch {
      deleteFailed = true
    }
  }

  func back() {
    navigation.goBack()
  }
}
