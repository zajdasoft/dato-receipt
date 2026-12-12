import Foundation

/// A receipt the user has saved: its capture, what they wrote about the purchase,
/// and where its PDF lives in the storage the user chose.
struct Receipt: Identifiable, Hashable, Sendable, Codable {
  let id: UUID
  var purchaseDescription: String
  /// When the receipt was captured; the file name and folder come from it.
  let createdAt: Date
  var page: ScannedPage
  var remoteFile: RemoteFile
  var uploadState: UploadState
  /// Earlier remote files of this receipt (before a rename or a new scan). Each
  /// is deleted only once the current file is stored, so the remote never
  /// loses its copy in between.
  var supersededRemoteFiles: [RemoteFile] = []
  /// `true` while the current PDF waits to replace an earlier one at the same
  /// path (a new scan, or a correction keeping the name). The provider still
  /// answers for the earlier file there, so only an upload of this version
  /// confirms it (R1). `nil` once confirmed, and in indexes written before.
  var remoteMayHoldOlderVersion: Bool?
}

/// How far the receipt's PDF got on its way to the storage.
enum UploadState: String, Hashable, Sendable, Codable {
  case uploading
  /// Confirmed stored off the phone.
  case uploaded
  case waitingForUpload
  /// Written, but no copy off the phone is confirmed (a folder on the phone, or
  /// a provider that cannot tell).
  case unconfirmed
}

/// A receipt's PDF in a storage provider: which provider, its folder path and
/// name, and the provider's own id for it once stored.
struct RemoteFile: Hashable, Sendable, Codable {
  /// Folder names from the provider's root, e.g. `["Účtenky", "2026", "12"]`.
  let folder: [String]
  let name: String
  /// `nil` for receipts saved before storage providers (#16): those are left where they are.
  var providerId: StorageProviderID?
  /// The provider's own id for the stored file (the OneDrive drive item id);
  /// `nil` until stored, or for providers that go by the path alone.
  var reference: String?

  init(folder: [String], name: String, providerId: StorageProviderID? = nil, reference: String? = nil) {
    self.folder = folder
    self.name = name
    self.providerId = providerId
    self.reference = reference
  }

  /// The same provider, folder and name, whatever the reference.
  func isSameLocation(as other: RemoteFile) -> Bool {
    providerId == other.providerId && folder == other.folder && name == other.name
  }
}

/// What the storage answered to an upload.
enum UploadOutcome: Hashable, Sendable {
  /// The file is confirmed stored off the phone.
  case stored
  /// Not stored yet (no connection, signed out, or still uploading).
  case pending
  /// Written, but no copy off the phone is confirmed.
  case unconfirmed

  init(_ state: UploadState) {
    switch state {
    case .uploaded:
      self = .stored
    case .unconfirmed:
      self = .unconfirmed
    case .uploading, .waitingForUpload:
      self = .pending
    }
  }
}

/// What the storage knows about one file right now.
enum RemoteFileStatus: Hashable, Sendable {
  case stored
  case pending
  case unconfirmed
  /// The file is not there (never written, or the write failed).
  case missing
}

/// A receipt right after saving, with what the upload answered.
struct SavedReceipt: Hashable, Sendable {
  let receipt: Receipt
  let outcome: UploadOutcome
}
