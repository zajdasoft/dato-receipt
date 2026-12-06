import Foundation

/// A pretend OneDrive: online it stores every upload at once; offline every
/// upload waits. Nothing leaves the phone.
@MainActor
final class SampleRemoteStore: RemoteStore {
  enum Connectivity {
    case online
    case offline
  }

  let folderName: String? = "OneDrive"
  let needsFolder = false
  private let connectivity: Connectivity
  private(set) var storedFiles: Set<RemoteFile> = []
  private(set) var pendingFiles: Set<RemoteFile> = []

  init(connectivity: Connectivity) {
    self.connectivity = connectivity
  }

  func chooseFolder(_ folder: URL) throws {}

  func upload(_ pdf: Data, to file: RemoteFile) async throws -> UploadOutcome {
    switch connectivity {
    case .online:
      storedFiles.insert(file)
      return .stored
    case .offline:
      pendingFiles.insert(file)
      return .pending
    }
  }

  func status(of file: RemoteFile) async -> RemoteFileStatus {
    if storedFiles.contains(file) {
      return .stored
    }
    return pendingFiles.contains(file) ? .pending : .missing
  }

  func delete(_ file: RemoteFile) async throws {
    storedFiles.remove(file)
    pendingFiles.remove(file)
  }
}
