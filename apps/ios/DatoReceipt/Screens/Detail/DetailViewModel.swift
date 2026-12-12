import Foundation
import Observation

/// Screen 6 · Detail: one receipt from the history and what can be done with it.
/// Odstranit asks first, naming the receipt's own storage, then deletes it
/// from the phone at once and from the storage now or once it can.
@MainActor
@Observable
final class DetailViewModel {
  var isConfirmingDelete = false
  private(set) var deleteFailed = false
  let storageChoice: StorageChoiceViewModel

  private let receiptId: Receipt.ID
  private let library: ReceiptLibrary
  private let navigation: any AppNavigation
  private let dateFormatter: ReceiptDateFormatter

  init(
    receiptId: Receipt.ID,
    library: ReceiptLibrary,
    storageChoice: StorageChoiceViewModel,
    navigation: any AppNavigation,
    dateFormatter: ReceiptDateFormatter
  ) {
    self.receiptId = receiptId
    self.library = library
    self.storageChoice = storageChoice
    self.navigation = navigation
    self.dateFormatter = dateFormatter
  }

  /// "Naskenovat znovu".
  var recaptureTitle: LocalizedStringResource {
    LocalizedStringResource("detail.rescan")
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

  /// Waiting only because the receipt's provider is signed out; Přihlásit shows.
  var waitsForSignIn: Bool {
    receipt.map { library.waitsForSignIn($0) } ?? false
  }

  /// "…i ze zvoleného úložiště (OneDrive)", or from the phone only when the
  /// receipt's storage keeps its file (cannot delete, or not in this build).
  var deleteMessage: LocalizedStringResource {
    guard let receipt, let provider = library.provider(of: receipt), provider.capabilities.contains(.deletes) else {
      return LocalizedStringResource("detail.delete.phoneOnly")
    }
    let storageName = String(localized: provider.name)
    return LocalizedStringResource("detail.delete.message \(storageName)")
  }

  /// Přihlásit: signs in to the receipt's provider, then asks it about the upload.
  func signIn() async {
    guard let providerId = receipt?.remoteFile.providerId else {
      return
    }
    await storageChoice.signIn(providerId)
    _ = await library.refreshUpload(of: receiptId)
  }

  func recapture() async {
    navigation.show(.scan(.replacement(of: receiptId)))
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
