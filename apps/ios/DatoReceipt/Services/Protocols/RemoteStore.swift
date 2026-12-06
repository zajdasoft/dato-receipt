import Foundation

/// The remote copy of the receipts (OneDrive), in a folder the user chooses.
@MainActor
protocol RemoteStore: AnyObject {
  /// The chosen folder's name, or `nil` until one is chosen.
  var folderName: String? { get }

  /// Whether the user has to choose a folder before anything can be stored.
  var needsFolder: Bool { get }

  /// Makes `folder` (from the system folder picker) the place receipts are stored.
  func chooseFolder(_ folder: URL) throws

  /// Writes the file; the outcome says whether it is confirmed on the remote.
  func upload(_ pdf: Data, to file: RemoteFile) async throws -> UploadOutcome

  /// What the store knows about the file now.
  func status(of file: RemoteFile) async -> RemoteFileStatus

  /// Removes the file; a file that is not there counts as removed.
  func delete(_ file: RemoteFile) async throws
}
