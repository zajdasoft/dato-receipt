import Foundation

/// A receipt the user has saved: its scan, what they wrote about the purchase,
/// and where its PDF lives on the remote store.
struct Receipt: Identifiable, Hashable, Sendable {
  let id: UUID
  var purchaseDescription: String
  /// When the receipt was captured; the file name and folder come from it.
  let createdAt: Date
  var page: ScannedPage
  var remoteFile: RemoteFile
  var uploadState: UploadState
}

/// How far the receipt's PDF got on its way to the remote store.
enum UploadState: Hashable, Sendable {
  case uploading
  case uploaded
  case waitingForUpload
}

/// A file on the remote store: its folder path and its name.
struct RemoteFile: Hashable, Sendable {
  /// Folder names from the root, e.g. `["Účtenky", "2026", "12"]`.
  let folder: [String]
  let name: String
}

/// What the remote store answered to an upload.
enum UploadOutcome: Hashable, Sendable {
  /// The file is stored remotely.
  case stored
  /// No connection; the store uploads the file once there is one.
  case waitingForConnection
}

/// A receipt right after saving, with what the upload answered.
struct SavedReceipt: Hashable, Sendable {
  let receipt: Receipt
  let outcome: UploadOutcome
}
