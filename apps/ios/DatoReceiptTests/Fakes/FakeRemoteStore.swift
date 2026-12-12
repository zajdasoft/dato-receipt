import Foundation
@testable import DatoReceipt

@MainActor
final class FakeRemoteStore: RemoteStore {
  enum Call: Equatable {
    case upload(RemoteFile)
    case delete(RemoteFile)
  }

  var folderName: String? = "OneDrive"
  var needsFolder = false
  var failsToChooseFolder = false
  var uploadOutcome: UploadOutcome = .stored
  var failsToUpload = false
  var failsToDelete = false
  /// What `status(of:)` answers for a file; an uploaded file not listed answers
  /// as `uploadOutcome` said, any other file `.missing`.
  var statuses: [RemoteFile: RemoteFileStatus] = [:]
  private(set) var chosenFolders: [URL] = []
  /// Uploads and deletes in the order they happened.
  private(set) var calls: [Call] = []

  var uploadedFiles: [RemoteFile] {
    calls.compactMap { call in
      if case .upload(let file) = call {
        return file
      }
      return nil
    }
  }

  var deletedFiles: [RemoteFile] {
    calls.compactMap { call in
      if case .delete(let file) = call {
        return file
      }
      return nil
    }
  }

  func chooseFolder(_ folder: URL) throws {
    if failsToChooseFolder {
      throw FakeFailure.unavailable
    }
    chosenFolders.append(folder)
    folderName = folder.lastPathComponent
    needsFolder = false
  }

  func upload(_ pdf: Data, to file: RemoteFile) async throws -> UploadOutcome {
    if failsToUpload {
      throw FakeFailure.unavailable
    }
    calls.append(.upload(file))
    return uploadOutcome
  }

  func status(of file: RemoteFile) async -> RemoteFileStatus {
    if let status = statuses[file] {
      return status
    }
    guard uploadedFiles.contains(file), !deletedFiles.contains(file) else {
      return .missing
    }
    switch uploadOutcome {
    case .stored:
      return .stored
    case .pending:
      return .pending
    case .unconfirmed:
      return .unconfirmed
    }
  }

  func delete(_ file: RemoteFile) async throws {
    if failsToDelete {
      throw FakeFailure.unavailable
    }
    calls.append(.delete(file))
  }
}
