import Foundation

/// The receipt rules in one place, over the services: saving composes the PDF,
/// keeps it on the phone and uploads it; replacing a file stores the new one
/// before the old one is deleted; deleting removes the receipt from the phone
/// at once and from its storage as soon as the provider can. Screens go
/// through it, never past it.
///
/// New receipts go to the provider the user chose; a saved receipt stays with
/// the provider it was saved to (its `RemoteFile.providerId`), also when the
/// user chooses another one later. Receipts from before storage providers, or
/// of a provider this build no longer has, are left where they are.
///
/// The offline queue is the history itself: every receipt not yet confirmed
/// is asked about again on `refreshUploads()`, and uploaded again from the
/// phone's PDF when its provider does not have it. A receipt is stored only
/// once its provider confirmed this version of the file (R1): while an
/// earlier file may still be at the same path, it is uploaded again instead
/// of asked about. Remote deletes that could not run wait in the store.
@MainActor
final class ReceiptLibrary {
  private let store: any ReceiptStore
  private let pdfComposer: any PDFComposer
  private let storage: StorageProviderRegistry
  private let fileNaming: any FileNaming

  init(store: any ReceiptStore, pdfComposer: any PDFComposer, storage: StorageProviderRegistry, fileNaming: any FileNaming) {
    self.store = store
    self.pdfComposer = pdfComposer
    self.storage = storage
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

  /// Whether the user has to choose a provider, or sign in to it, before saving.
  var needsStorage: Bool {
    storage.active?.isReady != true
  }

  /// The provider the receipt's PDF lives in, if this build has it.
  func provider(of receipt: Receipt) -> (any StorageProvider)? {
    storage.provider(id: receipt.remoteFile.providerId)
  }

  /// Whether the receipt waits for upload only because its provider is signed
  /// out, as opposed to waiting for a connection.
  func waitsForSignIn(_ receipt: Receipt) -> Bool {
    guard receipt.uploadState == .waitingForUpload || receipt.uploadState == .uploading,
      let provider = provider(of: receipt)
    else {
      return false
    }
    return provider.capabilities.contains(.needsSignIn) && !provider.isReady
  }

  /// Saves a new receipt from a capture, to the chosen provider.
  func addReceipt(page: ScannedPage, purchaseDescription: String) async throws -> SavedReceipt {
    guard let provider = storage.active else {
      throw ReceiptLibraryError.noStorageChosen
    }
    let text = Self.trimmed(purchaseDescription)
    let receipt = Receipt(
      id: UUID(),
      purchaseDescription: text,
      createdAt: page.capturedAt,
      page: page,
      remoteFile: remoteFile(for: text, createdAt: page.capturedAt, in: provider.id, excluding: nil),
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
    updated.remoteFile = try remoteFile(for: updated.purchaseDescription, createdAt: existing.createdAt, replacing: existing)
    return try await storeAndUpload(updated, replacing: existing.remoteFile)
  }

  /// Corrects the description of a saved receipt; its PDF is stored again under the new name.
  func updateDescription(of id: Receipt.ID, to purchaseDescription: String) async throws -> SavedReceipt {
    let existing = try existingReceipt(id: id)
    var updated = existing
    updated.purchaseDescription = Self.trimmed(purchaseDescription)
    updated.remoteFile = try remoteFile(for: updated.purchaseDescription, createdAt: existing.createdAt, replacing: existing)
    return try await storeAndUpload(updated, replacing: existing.remoteFile)
  }

  /// Deletes the receipt from the phone at once; every file it had in its
  /// storage is queued and goes on the next `refreshUploads()`, so Odstranit
  /// never waits for the storage. The remote deletes are queued in the store
  /// before the receipt goes, so a restart in between loses none. Files of a
  /// provider this build does not have, or that cannot delete, stay where
  /// they are.
  func delete(id: Receipt.ID) async throws {
    let receipt = try existingReceipt(id: id)
    let remoteFiles = ([receipt.remoteFile] + receipt.supersededRemoteFiles).filter { file in
      storage.provider(id: file.providerId)?.capabilities.contains(.deletes) == true
    }
    let queued = store.pendingRemoteDeletes
    if !remoteFiles.isEmpty {
      try await store.savePendingRemoteDeletes(queued + remoteFiles)
    }
    do {
      try await store.delete(id: id)
    } catch {
      if !remoteFiles.isEmpty {
        try? await store.savePendingRemoteDeletes(queued)
      }
      throw error
    }
  }

  /// Runs the queued remote deletes, then asks the storage about every
  /// receipt not yet confirmed uploaded or with earlier files to delete.
  func refreshUploads() async {
    await runPendingRemoteDeletes()
    for receipt in store.receipts where needsRefresh(receipt) {
      _ = await refresh(receipt)
    }
  }

  /// Asks the storage about one receipt and records the answer; uploads the
  /// PDF again when the provider does not have the file. `nil` once the
  /// receipt is gone.
  func refreshUpload(of id: Receipt.ID) async -> Receipt? {
    guard let receipt = store.receipt(id: id) else {
      return nil
    }
    return await refresh(receipt)
  }

  /// A receipt not confirmed yet, or with an earlier file that a provider here can still delete.
  private func needsRefresh(_ receipt: Receipt) -> Bool {
    receipt.uploadState != .uploaded
      || receipt.supersededRemoteFiles.contains { storage.provider(id: $0.providerId) != nil }
  }

  /// Saves the answer only onto the record it was asked for: a receipt
  /// deleted meanwhile stays deleted, and one corrected, rescanned or
  /// refreshed by another path meanwhile keeps that newer record (the next
  /// refresh asks about it). After every answer from the storage the record
  /// is read again, and an older copy neither uploads nor deletes anything.
  private func refresh(_ receipt: Receipt) async -> Receipt? {
    var updated = receipt
    if let provider = storage.provider(id: receipt.remoteFile.providerId) {
      if receipt.remoteMayHoldOlderVersion == true {
        if let result = await uploadAgain(receipt, to: provider) {
          Self.record(result, in: &updated)
        }
      } else {
        switch Self.confirmable(await provider.status(of: receipt.remoteFile), by: provider) {
        case .stored:
          updated.uploadState = .uploaded
        case .pending:
          updated.uploadState = .waitingForUpload
        case .unconfirmed:
          updated.uploadState = .unconfirmed
        case .missing:
          if store.receipt(id: receipt.id) == receipt, let result = await uploadAgain(receipt, to: provider) {
            Self.record(result, in: &updated)
          }
        }
      }
    }
    guard let current = store.receipt(id: receipt.id) else {
      return nil
    }
    guard current == receipt else {
      return current
    }
    await removeSupersededFiles(of: &updated)
    guard let current = store.receipt(id: receipt.id) else {
      return nil
    }
    guard current == receipt else {
      return current
    }
    if updated != receipt {
      try? await store.save(updated)
    }
    return updated
  }

  private func uploadAgain(_ receipt: Receipt, to provider: any StorageProvider) async -> UploadResult? {
    guard let file = store.pdfFile(of: receipt.id), let pdf = try? Data(contentsOf: file) else {
      return nil
    }
    guard let result = try? await provider.upload(pdf, to: receipt.remoteFile) else {
      return nil
    }
    return UploadResult(outcome: Self.confirmable(result.outcome, by: provider), reference: result.reference)
  }

  private func storeAndUpload(_ receipt: Receipt, replacing previousFile: RemoteFile?) async throws -> SavedReceipt {
    let pdf = try await pdfComposer.composePDF(of: receipt.page, purchaseDescription: receipt.purchaseDescription)
    var receipt = receipt
    receipt.uploadState = .uploading
    let replacesAtTheSamePath =
      previousFile?.isSameLocation(as: receipt.remoteFile) == true
      || receipt.supersededRemoteFiles.contains { $0.isSameLocation(as: receipt.remoteFile) }
    if replacesAtTheSamePath {
      receipt.remoteMayHoldOlderVersion = true
    }
    if let previousFile, !previousFile.isSameLocation(as: receipt.remoteFile),
      !receipt.supersededRemoteFiles.contains(where: { $0.isSameLocation(as: previousFile) })
    {
      receipt.supersededRemoteFiles.append(previousFile)
    }
    receipt.supersededRemoteFiles.removeAll { $0.isSameLocation(as: receipt.remoteFile) }
    try await store.savePDF(pdf, of: receipt.id)
    try await store.save(receipt)
    var outcome = UploadOutcome.pending
    receipt.uploadState = .waitingForUpload
    if let provider = storage.provider(id: receipt.remoteFile.providerId),
      let result = try? await provider.upload(pdf, to: receipt.remoteFile)
    {
      outcome = Self.confirmable(result.outcome, by: provider)
      Self.record(UploadResult(outcome: outcome, reference: result.reference), in: &receipt)
    }
    await removeSupersededFiles(of: &receipt)
    guard store.receipt(id: receipt.id) != nil else {
      try await queueRemoteDelete(of: receipt.remoteFile)
      return SavedReceipt(receipt: receipt, outcome: outcome)
    }
    try await store.save(receipt)
    return SavedReceipt(receipt: receipt, outcome: outcome)
  }

  /// A receipt deleted while its upload was in flight: Odstranit queued its
  /// file, but that delete may have run before the upload landed, so the
  /// file is queued once more, with the reference the upload answered.
  private func queueRemoteDelete(of file: RemoteFile) async throws {
    guard storage.provider(id: file.providerId)?.capabilities.contains(.deletes) == true else {
      return
    }
    try await store.savePendingRemoteDeletes(store.pendingRemoteDeletes + [file])
  }

  /// Deletes earlier files once the current one is written: confirmed stored,
  /// or written where the provider cannot confirm more. While the current file
  /// is still pending, the earlier ones stay. Files a provider cannot delete,
  /// and files from before storage providers, are let go (they stay where
  /// they are); files of a provider this build does not have are kept track
  /// of, without being asked about. Just before each delete the stored record
  /// is read again: a file it no longer lists as earlier, or that is its
  /// current file, is not deleted.
  private func removeSupersededFiles(of receipt: inout Receipt) async {
    guard receipt.uploadState == .uploaded || receipt.uploadState == .unconfirmed else {
      return
    }
    var remaining: [RemoteFile] = []
    for file in receipt.supersededRemoteFiles {
      guard file.providerId != nil else {
        continue
      }
      guard let provider = storage.provider(id: file.providerId) else {
        remaining.append(file)
        continue
      }
      guard provider.capabilities.contains(.deletes) else {
        continue
      }
      guard isStillSuperseded(file, of: receipt.id) else {
        remaining.append(file)
        continue
      }
      do {
        try await provider.delete(file)
      } catch {
        remaining.append(file)
      }
    }
    receipt.supersededRemoteFiles = remaining
  }

  private func isStillSuperseded(_ file: RemoteFile, of id: Receipt.ID) -> Bool {
    guard let current = store.receipt(id: id) else {
      return false
    }
    return !file.isSameLocation(as: current.remoteFile)
      && current.supersededRemoteFiles.contains { $0.isSameLocation(as: file) }
  }

  /// Deletes the queued remote files a provider here can delete now; the rest stay queued.
  private func runPendingRemoteDeletes() async {
    let queued = store.pendingRemoteDeletes
    var done: [RemoteFile] = []
    for file in queued {
      guard let provider = storage.provider(id: file.providerId), provider.capabilities.contains(.deletes) else {
        continue
      }
      if (try? await provider.delete(file)) != nil {
        done.append(file)
      }
    }
    guard !done.isEmpty else {
      return
    }
    var remaining = store.pendingRemoteDeletes
    for file in done {
      if let index = remaining.firstIndex(of: file) {
        remaining.remove(at: index)
      }
    }
    try? await store.savePendingRemoteDeletes(remaining)
  }

  /// A corrected receipt stays with its provider; one from before providers,
  /// or of a provider this build does not have, moves to the chosen one.
  private func remoteFile(for purchaseDescription: String, createdAt: Date, replacing existing: Receipt) throws -> RemoteFile {
    let providerId: StorageProviderID
    if let own = storage.provider(id: existing.remoteFile.providerId) {
      providerId = own.id
    } else if let active = storage.active {
      providerId = active.id
    } else {
      throw ReceiptLibraryError.noStorageChosen
    }
    return remoteFile(for: purchaseDescription, createdAt: createdAt, in: providerId, excluding: existing.id)
  }

  /// Names in use: every other receipt's files, the receipt's own earlier
  /// files still to be deleted (so a correction back to an earlier name never
  /// gets a path a pending delete would remove), and the queued remote deletes.
  private func remoteFile(
    for purchaseDescription: String,
    createdAt: Date,
    in providerId: StorageProviderID,
    excluding id: Receipt.ID?
  ) -> RemoteFile {
    let folder = fileNaming.folder(for: createdAt, template: storage.folderTemplate(for: providerId))
    let takenNames = (store.receipts
      .flatMap { $0.id == id ? $0.supersededRemoteFiles : [$0.remoteFile] + $0.supersededRemoteFiles }
      + store.pendingRemoteDeletes)
      .filter { $0.folder == folder }
      .map(\.name)
    let name = fileNaming.fileName(
      purchaseDescription: purchaseDescription,
      createdAt: createdAt,
      takenNames: Set(takenNames)
    )
    return RemoteFile(folder: folder, name: name, providerId: providerId)
  }

  private func existingReceipt(id: Receipt.ID) throws -> Receipt {
    guard let receipt = store.receipt(id: id) else {
      throw ReceiptLibraryError.receiptNotFound
    }
    return receipt
  }

  /// R1 by capability: only a provider that confirms a copy off the phone can report it stored.
  private static func confirmable(_ outcome: UploadOutcome, by provider: any StorageProvider) -> UploadOutcome {
    outcome == .stored && !provider.capabilities.contains(.confirmsStorage) ? .unconfirmed : outcome
  }

  private static func confirmable(_ status: RemoteFileStatus, by provider: any StorageProvider) -> RemoteFileStatus {
    status == .stored && !provider.capabilities.contains(.confirmsStorage) ? .unconfirmed : status
  }

  /// Takes over an upload's answer; a confirmed or written file is this
  /// version, so no earlier one is left to mistake for it.
  private static func record(_ result: UploadResult, in receipt: inout Receipt) {
    receipt.uploadState = uploadState(for: result.outcome)
    receipt.remoteFile.reference = result.reference ?? receipt.remoteFile.reference
    if result.outcome != .pending {
      receipt.remoteMayHoldOlderVersion = nil
    }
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
  /// No storage provider is chosen yet; the screen asks the user first.
  case noStorageChosen
}
