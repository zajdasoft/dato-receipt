import Foundation

/// A receipt the user has saved: its capture, what they wrote about the purchase,
/// and where its PDF lives on the remote store.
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
}

/// How far the receipt's PDF got on its way to the remote store.
enum UploadState: String, Hashable, Sendable, Codable {
  case uploading
  /// Confirmed stored on the remote store.
  case uploaded
  case waitingForUpload
  /// Written to the remote folder, but its provider does not report whether it is uploaded.
  case unconfirmed
}

/// A file on the remote store: its folder path and its name.
struct RemoteFile: Hashable, Sendable, Codable {
  /// Folder names from the chosen root, e.g. `["Účtenky", "2026", "12"]`.
  let folder: [String]
  let name: String
}

/// What the remote store answered to an upload.
enum UploadOutcome: Hashable, Sendable {
  /// The file is confirmed stored remotely.
  case stored
  /// Not stored remotely yet (no connection, or still uploading).
  case pending
  /// Written, but the store cannot tell whether it reached the remote.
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

/// What the remote store knows about one file right now.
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
