import Foundation

/// A pretend OneDrive: online it stores every upload at once; offline every
/// upload waits. Nothing leaves the phone.
@MainActor
final class SampleRemoteStore: RemoteStore {
  enum Connectivity {
    case online
    case offline
  }

  let accountName: String?
  private let connectivity: Connectivity
  private(set) var storedFiles: Set<RemoteFile> = []

  init(connectivity: Connectivity, accountName: String? = "jana.novakova@example.cz") {
    self.connectivity = connectivity
    self.accountName = accountName
  }

  func upload(_ pdf: Data, to file: RemoteFile) async -> UploadOutcome {
    switch connectivity {
    case .online:
      storedFiles.insert(file)
      return .stored
    case .offline:
      return .waitingForConnection
    }
  }

  func delete(_ file: RemoteFile) async throws {
    storedFiles.remove(file)
  }
}
