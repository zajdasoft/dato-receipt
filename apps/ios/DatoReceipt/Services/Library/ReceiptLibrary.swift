import Foundation

/// The receipt rules in one place, over the services: saving composes the PDF,
/// keeps the receipt on the phone and uploads it; deleting removes it from the
/// phone and from the remote store. Screens go through it, never past it.
@MainActor
final class ReceiptLibrary {
  private let store: any ReceiptStore
  private let pdfComposer: any PDFComposer
  private let remoteStore: any RemoteStore
  private let fileNaming: any FileNaming

  init(store: any ReceiptStore, pdfComposer: any PDFComposer, remoteStore: any RemoteStore, fileNaming: any FileNaming) {
    self.store = store
    self.pdfComposer = pdfComposer
    self.remoteStore = remoteStore
    self.fileNaming = fileNaming
  }

  /// Every saved receipt, newest first.
  var receipts: [Receipt] {
    store.receipts
  }

  func receipt(id: Receipt.ID) -> Receipt? {
    store.receipt(id: id)
  }

  /// Saves a new receipt from a captured page.
  func addReceipt(page: ScannedPage, purchaseDescription: String) async throws -> SavedReceipt {
    let text = Self.trimmed(purchaseDescription)
    let receipt = Receipt(
      id: UUID(),
      purchaseDescription: text,
      createdAt: page.capturedAt,
      page: page,
      remoteFile: remoteFile(for: text, createdAt: page.capturedAt, excluding: nil),
      uploadState: .uploading
    )
    return try await storeAndUpload(receipt, replacing: nil)
  }

  /// Replaces the scan of a saved receipt, and its description.
  func replaceScan(of id: Receipt.ID, with page: ScannedPage, purchaseDescription: String) async throws -> SavedReceipt {
    let existing = try existingReceipt(id: id)
    var updated = existing
    updated.page = page
    updated.purchaseDescription = Self.trimmed(purchaseDescription)
    updated.remoteFile = remoteFile(for: updated.purchaseDescription, createdAt: existing.createdAt, excluding: id)
    return try await storeAndUpload(updated, replacing: existing.remoteFile)
  }

  /// Corrects the description of a saved receipt; its PDF is stored again under the new name.
  func updateDescription(of id: Receipt.ID, to purchaseDescription: String) async throws -> SavedReceipt {
    let existing = try existingReceipt(id: id)
    var updated = existing
    updated.purchaseDescription = Self.trimmed(purchaseDescription)
    updated.remoteFile = remoteFile(for: updated.purchaseDescription, createdAt: existing.createdAt, excluding: id)
    return try await storeAndUpload(updated, replacing: existing.remoteFile)
  }

  /// Deletes the receipt from the remote store and from the phone.
  func delete(id: Receipt.ID) async throws {
    let receipt = try existingReceipt(id: id)
    try await remoteStore.delete(receipt.remoteFile)
    try await store.delete(id: id)
  }

  private func storeAndUpload(_ receipt: Receipt, replacing previousFile: RemoteFile?) async throws -> SavedReceipt {
    let pdf = try await pdfComposer.composePDF(of: receipt.page, purchaseDescription: receipt.purchaseDescription)
    var receipt = receipt
    receipt.uploadState = .uploading
    try await store.save(receipt)
    if let previousFile, previousFile != receipt.remoteFile {
      try await remoteStore.delete(previousFile)
    }
    let outcome = await remoteStore.upload(pdf, to: receipt.remoteFile)
    switch outcome {
    case .stored:
      receipt.uploadState = .uploaded
    case .waitingForConnection:
      receipt.uploadState = .waitingForUpload
    }
    try await store.save(receipt)
    return SavedReceipt(receipt: receipt, outcome: outcome)
  }

  private func remoteFile(for purchaseDescription: String, createdAt: Date, excluding id: Receipt.ID?) -> RemoteFile {
    let folder = fileNaming.folder(for: createdAt)
    let takenNames = store.receipts
      .filter { $0.id != id && $0.remoteFile.folder == folder }
      .map(\.remoteFile.name)
    let name = fileNaming.fileName(
      purchaseDescription: purchaseDescription,
      createdAt: createdAt,
      takenNames: Set(takenNames)
    )
    return RemoteFile(folder: folder, name: name)
  }

  private func existingReceipt(id: Receipt.ID) throws -> Receipt {
    guard let receipt = store.receipt(id: id) else {
      throw ReceiptLibraryError.receiptNotFound
    }
    return receipt
  }

  private static func trimmed(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

enum ReceiptLibraryError: Error, Equatable {
  case receiptNotFound
}
