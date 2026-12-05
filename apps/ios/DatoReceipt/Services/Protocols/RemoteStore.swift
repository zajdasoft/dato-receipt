import Foundation

/// The remote copy of the receipts (OneDrive).
@MainActor
protocol RemoteStore: AnyObject {
  /// The signed-in account, or `nil` when nobody is signed in.
  var accountName: String? { get }

  /// Uploads the file, or keeps it for later when there is no connection.
  func upload(_ pdf: Data, to file: RemoteFile) async -> UploadOutcome

  /// Removes the file, or the upload still waiting for it. Without a connection
  /// the removal waits for one; it throws only when it cannot even do that.
  func delete(_ file: RemoteFile) async throws
}
