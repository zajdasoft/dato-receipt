import Foundation

/// The receipt rules in one place, over the services: saving composes the PDF,
/// keeps it on the phone and uploads it; replacing a file stores the new one
/// before the old one is deleted; deleting removes the receipt from the remote
/// store and the phone. Screens go through it, never past it.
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

  /// The receipt's PDF on the phone, if there is one.
  func pdfFile(of id: Receipt.ID) -> URL? {
    store.pdfFile(of: id)
  }

  /// Whether the user has to choose the remote folder before saving.
  var needsFolder: Bool {
    remoteStore.needsFolder
  }

  func chooseFolder(_ folder: URL) throws {
    try remoteStore.chooseFolder(folder)
  }

  /// Saves a new receipt from a capture.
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

  /// Replaces the capture of a saved receipt, and its description.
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

  /// Deletes the receipt from the remote store (every file it had) and then from the phone.
  func delete(id: Receipt.ID) async throws {
    let receipt = try existingReceipt(id: id)
    for file in [receipt.remoteFile] + receipt.supersededRemoteFiles {
      try await remoteStore.delete(file)
    }
    try await store.delete(id: id)
  }

  /// Asks the remote store about every receipt not yet confirmed uploaded.
  func refreshUploads() async {
    for receipt in store.receipts where receipt.uploadState != .uploaded || !receipt.supersededRemoteFiles.isEmpty {
      _ = await refresh(receipt)
    }
  }

  /// Asks the remote store about one receipt and records the answer; uploads
  /// the PDF again when the remote file is missing.
  func refreshUpload(of id: Receipt.ID) async -> Receipt? {
    guard let receipt = store.receipt(id: id) else {
      return nil
    }
    return await refresh(receipt)
  }

  private func refresh(_ receipt: Receipt) async -> Receipt {
    var updated = receipt
    switch await remoteStore.status(of: receipt.remoteFile) {
    case .stored:
      updated.uploadState = .uploaded
    case .pending:
      updated.uploadState = .waitingForUpload
    case .unconfirmed:
      updated.uploadState = .unconfirmed
    case .missing:
      if let outcome = await uploadAgain(receipt) {
        updated.uploadState = Self.uploadState(for: outcome)
      }
    }
    await removeSupersededFiles(of: &updated)
    if updated != receipt {
      try? await store.save(updated)
    }
    return updated
  }

  private func uploadAgain(_ receipt: Receipt) async -> UploadOutcome? {
    guard let file = store.pdfFile(of: receipt.id), let pdf = try? Data(contentsOf: file) else {
      return nil
    }
    return try? await remoteStore.upload(pdf, to: receipt.remoteFile)
  }

  private func storeAndUpload(_ receipt: Receipt, replacing previousFile: RemoteFile?) async throws -> SavedReceipt {
    let pdf = try await pdfComposer.composePDF(of: receipt.page, purchaseDescription: receipt.purchaseDescription)
    var receipt = receipt
    receipt.uploadState = .uploading
    if let previousFile, previousFile != receipt.remoteFile, !receipt.supersededRemoteFiles.contains(previousFile) {
      receipt.supersededRemoteFiles.append(previousFile)
    }
    receipt.supersededRemoteFiles.removeAll { $0 == receipt.remoteFile }
    try await store.savePDF(pdf, of: receipt.id)
    try await store.save(receipt)
    let outcome: UploadOutcome
    do {
      outcome = try await remoteStore.upload(pdf, to: receipt.remoteFile)
    } catch {
      outcome = .pending
    }
    receipt.uploadState = Self.uploadState(for: outcome)
    await removeSupersededFiles(of: &receipt)
    try await store.save(receipt)
    return SavedReceipt(receipt: receipt, outcome: outcome)
  }

  /// Deletes earlier remote files once the current one is in the remote folder:
  /// confirmed uploaded, or written where the provider cannot report more.
  /// While the current file is still pending, the earlier ones stay.
  private func removeSupersededFiles(of receipt: inout Receipt) async {
    guard receipt.uploadState == .uploaded || receipt.uploadState == .unconfirmed else {
      return
    }
    var remaining: [RemoteFile] = []
    for file in receipt.supersededRemoteFiles {
      do {
        try await remoteStore.delete(file)
      } catch {
        remaining.append(file)
      }
    }
    receipt.supersededRemoteFiles = remaining
  }

  private func remoteFile(for purchaseDescription: String, createdAt: Date, excluding id: Receipt.ID?) -> RemoteFile {
    let folder = fileNaming.folder(for: createdAt)
    let takenNames = store.receipts
      .filter { $0.id != id }
      .flatMap { [$0.remoteFile] + $0.supersededRemoteFiles }
      .filter { $0.folder == folder }
      .map(\.name)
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

  private static func uploadState(for outcome: UploadOutcome) -> UploadState {
    switch outcome {
    case .stored:
      .uploaded
    case .pending:
      .waitingForUpload
    case .unconfirmed:
      .unconfirmed
    }
  }

  private static func trimmed(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

enum ReceiptLibraryError: Error, Equatable {
  case receiptNotFound
}
