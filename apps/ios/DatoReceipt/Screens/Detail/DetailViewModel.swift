import Foundation
import Observation

/// Screen 6 · Detail: one receipt from the history and what can be done with it.
/// Odstranit asks first, then deletes on the phone and on the remote store.
@MainActor
@Observable
final class DetailViewModel {
  var isConfirmingDelete = false
  private(set) var deleteFailed = false

  private let receiptId: Receipt.ID
  private let library: ReceiptLibrary
  private let navigation: any AppNavigation
  private let dateFormatter: ReceiptDateFormatter

  init(receiptId: Receipt.ID, library: ReceiptLibrary, navigation: any AppNavigation, dateFormatter: ReceiptDateFormatter) {
    self.receiptId = receiptId
    self.library = library
    self.navigation = navigation
    self.dateFormatter = dateFormatter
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

  var uploadState: UploadState? {
    receipt?.uploadState
  }

  func rescan() {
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
