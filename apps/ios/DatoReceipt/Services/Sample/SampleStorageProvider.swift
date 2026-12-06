import Foundation
import Observation

/// Pretend storage for the UI tests and previews: a OneDrive that signs in at
/// once and, online, confirms every upload (offline every upload waits), and
/// a folder on the phone that writes at once but never confirms a copy off
/// the phone. Nothing leaves the phone and nothing is written to disk.
@MainActor
@Observable
final class SampleStorageProvider: StorageProvider {
  enum Connectivity {
    case online
    case offline
  }

  static let sampleAccount = "jana.novakova@example.com"

  let id: StorageProviderID
  let name: LocalizedStringResource
  let symbolName: String
  let capabilities: StorageCapabilities
  private(set) var isReady: Bool
  private(set) var account: String?
  @ObservationIgnored private let connectivity: Connectivity
  @ObservationIgnored private let fixedSummary: LocalizedStringResource?
  @ObservationIgnored private(set) var storedFiles: [RemoteFile] = []

  private init(
    id: StorageProviderID,
    name: LocalizedStringResource,
    symbolName: String,
    capabilities: StorageCapabilities,
    signedIn: Bool,
    connectivity: Connectivity,
    fixedSummary: LocalizedStringResource?
  ) {
    self.id = id
    self.name = name
    self.symbolName = symbolName
    self.capabilities = capabilities
    self.connectivity = connectivity
    self.fixedSummary = fixedSummary
    isReady = signedIn || !capabilities.contains(.needsSignIn)
    account = signedIn ? Self.sampleAccount : nil
  }

  static func oneDrive(signedIn: Bool, connectivity: Connectivity) -> SampleStorageProvider {
    SampleStorageProvider(
      id: .oneDrive,
      name: LocalizedStringResource("storage.oneDrive.name"),
      symbolName: "cloud",
      capabilities: [.needsSignIn, .confirmsStorage, .deletes],
      signedIn: signedIn,
      connectivity: connectivity,
      fixedSummary: nil
    )
  }

  static func onThisPhone() -> SampleStorageProvider {
    SampleStorageProvider(
      id: .onThisPhone,
      name: LocalizedStringResource("storage.onThisPhone.name"),
      symbolName: "iphone",
      capabilities: [.deletes],
      signedIn: false,
      connectivity: .online,
      fixedSummary: LocalizedStringResource("storage.onThisPhone.summary")
    )
  }

  var summary: LocalizedStringResource {
    if let fixedSummary {
      return fixedSummary
    }
    return account.map { LocalizedStringResource("storage.account \($0)") } ?? LocalizedStringResource("storage.signedOut")
  }

  func signIn() async throws {
    isReady = true
    if capabilities.contains(.needsSignIn) {
      account = Self.sampleAccount
    }
  }

  func signOut() async {
    guard capabilities.contains(.needsSignIn) else {
      return
    }
    isReady = false
    account = nil
  }

  func upload(_ pdf: Data, to file: RemoteFile) async throws -> UploadResult {
    guard isReady, connectivity == .online else {
      return UploadResult(outcome: .pending, reference: nil)
    }
    storedFiles.removeAll { $0.isSameLocation(as: file) }
    storedFiles.append(file)
    return UploadResult(outcome: .stored, reference: nil)
  }

  func status(of file: RemoteFile) async -> RemoteFileStatus {
    guard isReady else {
      return .pending
    }
    if storedFiles.contains(where: { $0.isSameLocation(as: file) }) {
      return .stored
    }
    return connectivity == .online ? .missing : .pending
  }

  func delete(_ file: RemoteFile) async throws {
    storedFiles.removeAll { $0.isSameLocation(as: file) }
  }
}
