import Foundation
import Observation

extension StorageProviderID {
  static let onThisPhone = StorageProviderID(rawValue: "local")
}

/// "Na mém iPhonu": PDFs in `<root>/<folder>/` (its folder template), where root is the
/// app's Documents folder, which the Files app shows under On My iPhone ›
/// Účtenky. No account, always ready; it writes at once. It never confirms a
/// copy off the phone (R1): the folder is on the same phone as the history.
@MainActor
@Observable
final class LocalFolderProvider: StorageProvider {
  let id = StorageProviderID.onThisPhone
  let name = LocalizedStringResource("storage.onThisPhone.name")
  let symbolName = "iphone"
  let capabilities: StorageCapabilities = [.deletes]
  let isReady = true
  let account: String? = nil
  let summary = LocalizedStringResource("storage.onThisPhone.summary")

  @ObservationIgnored private let root: URL

  init(root: URL) {
    self.root = root
  }

  /// The app's Documents folder.
  static func documentsFolder() -> URL {
    let fileManager = FileManager.default
    return fileManager.urls(for: .documentDirectory, in: .userDomainMask).first ?? fileManager.temporaryDirectory
  }

  func signIn() async throws {}

  func signOut() async {}

  func upload(_ pdf: Data, to file: RemoteFile) async throws -> UploadResult {
    let target = url(of: file)
    try await Task.detached {
      try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
      try pdf.write(to: target, options: .atomic)
    }.value
    return UploadResult(outcome: .stored, reference: nil)
  }

  func status(of file: RemoteFile) async -> RemoteFileStatus {
    FileManager.default.fileExists(atPath: url(of: file).path) ? .stored : .missing
  }

  func delete(_ file: RemoteFile) async throws {
    let target = url(of: file)
    try await Task.detached {
      if FileManager.default.fileExists(atPath: target.path) {
        try FileManager.default.removeItem(at: target)
      }
    }.value
  }

  private func url(of file: RemoteFile) -> URL {
    file.folder
      .reduce(root) { folder, name in folder.appendingPathComponent(name, isDirectory: true) }
      .appendingPathComponent(file.name)
  }
}
