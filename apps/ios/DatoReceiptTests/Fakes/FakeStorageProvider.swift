import Foundation
import Observation
@testable import DatoReceipt

/// A storage provider in memory that records what it was asked, for the
/// library, the screens and the contract tests. A test-only type, so it also
/// shows that a provider the app has never seen works without changes to
/// screens or `ReceiptLibrary` (acceptance 6).
@MainActor
@Observable
final class FakeStorageProvider: StorageProvider {
  enum Call: Equatable {
    case upload(RemoteFile)
    case delete(RemoteFile)
  }

  let id: StorageProviderID
  var name = LocalizedStringResource("storage.oneDrive.name")
  let symbolName = "externaldrive"
  var capabilities: StorageCapabilities
  var isReady = true
  var account: String? = "jana@example.com"
  var uploadOutcome: UploadOutcome = .stored
  /// The reference an upload answers with; `nil` like a path-based provider.
  var uploadReference: String?
  var failsToUpload = false
  var failsToDelete = false
  var failsToSignIn = false
  /// What `status(of:)` answers for a file (by location); a file whose last
  /// call was an upload answers as `uploadOutcome` said, any other `.missing`.
  var statuses: [RemoteFile: RemoteFileStatus] = [:]
  /// Holds every upload until `releaseUploads()`, to see the screen while it saves.
  var holdsUploads = false
  private(set) var heldUploads: [CheckedContinuation<Void, Never>] = []
  /// Holds every `status(of:)` until `releaseStatusRequests()`, to act while a refresh is in flight.
  var holdsStatusRequests = false
  private(set) var heldStatusRequests: [CheckedContinuation<Void, Never>] = []
  /// Holds every delete until `releaseDeletes()`, to see who waits for the storage.
  var holdsDeletes = false
  private(set) var heldDeletes: [CheckedContinuation<Void, Never>] = []
  /// How often `status(of:)` was asked.
  private(set) var statusRequests = 0
  private(set) var signIns = 0
  private(set) var signOuts = 0
  /// Uploads and deletes in the order they happened.
  private(set) var calls: [Call] = []

  init(id: StorageProviderID = TestData.providerId, capabilities: StorageCapabilities = [.confirmsStorage, .deletes]) {
    self.id = id
    self.capabilities = capabilities
  }

  var summary: LocalizedStringResource {
    account.map { LocalizedStringResource("storage.account \($0)") } ?? LocalizedStringResource("storage.signedOut")
  }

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

  func signIn() async throws {
    signIns += 1
    if failsToSignIn {
      throw FakeFailure.unavailable
    }
    isReady = true
    account = "jana@example.com"
  }

  func signOut() async {
    signOuts += 1
    isReady = false
    account = nil
  }

  func upload(_ pdf: Data, to file: RemoteFile) async throws -> UploadResult {
    if holdsUploads {
      await withCheckedContinuation { heldUploads.append($0) }
    }
    if failsToUpload {
      throw FakeFailure.unavailable
    }
    calls.append(.upload(file))
    return UploadResult(outcome: uploadOutcome, reference: uploadReference)
  }

  func releaseUploads() {
    holdsUploads = false
    let held = heldUploads
    heldUploads = []
    held.forEach { $0.resume() }
  }

  func releaseStatusRequests() {
    holdsStatusRequests = false
    let held = heldStatusRequests
    heldStatusRequests = []
    held.forEach { $0.resume() }
  }

  func releaseDeletes() {
    holdsDeletes = false
    let held = heldDeletes
    heldDeletes = []
    held.forEach { $0.resume() }
  }

  func status(of file: RemoteFile) async -> RemoteFileStatus {
    statusRequests += 1
    if holdsStatusRequests {
      await withCheckedContinuation { heldStatusRequests.append($0) }
    }
    if let status = statuses.first(where: { $0.key.isSameLocation(as: file) })?.value {
      return status
    }
    let lastCall = calls.last { call in
      switch call {
      case .upload(let called), .delete(let called):
        called.isSameLocation(as: file)
      }
    }
    guard case .upload = lastCall else {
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
    if holdsDeletes {
      await withCheckedContinuation { heldDeletes.append($0) }
    }
    if failsToDelete {
      throw FakeFailure.unavailable
    }
    calls.append(.delete(file))
  }
}
