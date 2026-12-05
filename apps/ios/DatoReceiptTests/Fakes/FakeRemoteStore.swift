import Foundation
@testable import DatoReceipt

@MainActor
final class FakeRemoteStore: RemoteStore {
  var accountName: String? = "test@example.com"
  var uploadOutcome: UploadOutcome = .stored
  var failsToDelete = false
  private(set) var uploadedFiles: [RemoteFile] = []
  private(set) var deletedFiles: [RemoteFile] = []

  func upload(_ pdf: Data, to file: RemoteFile) async -> UploadOutcome {
    uploadedFiles.append(file)
    return uploadOutcome
  }

  func delete(_ file: RemoteFile) async throws {
    if failsToDelete {
      throw FakeFailure.unavailable
    }
    deletedFiles.append(file)
  }
}
