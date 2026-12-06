import Foundation

/// OneDrive through the iOS Files app: the user picks a folder once in the
/// system folder picker (the OneDrive app must be installed and enabled in
/// Files); the folder is kept as a security-scoped bookmark. Files are written
/// to `<folder>/Účtenky/<year>/<month>/` and the OneDrive app uploads them.
/// Whether a file is uploaded comes from the provider's `ubiquitousItem…`
/// resource values; a provider that does not report them gives `unconfirmed`.
@MainActor
final class FolderRemoteStore: RemoteStore {
  static let bookmarkKey = "remoteFolderBookmark"

  private let defaults: UserDefaults
  private var folder: URL?

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    folder = Self.resolveBookmark(in: defaults)
  }

  var folderName: String? {
    folder?.lastPathComponent
  }

  var needsFolder: Bool {
    folder == nil
  }

  func chooseFolder(_ folder: URL) throws {
    let bookmark = try FolderFiles.withAccess(to: folder) {
      try folder.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
    }
    defaults.set(bookmark, forKey: Self.bookmarkKey)
    self.folder = folder
  }

  func upload(_ pdf: Data, to file: RemoteFile) async throws -> UploadOutcome {
    let root = try chosenFolder()
    let status = try await Task.detached {
      try FolderFiles.write(pdf, to: file, in: root)
      return FolderFiles.status(of: file, in: root)
    }.value
    switch status {
    case .stored:
      return .stored
    case .unconfirmed:
      return .unconfirmed
    case .pending, .missing:
      return .pending
    }
  }

  func status(of file: RemoteFile) async -> RemoteFileStatus {
    guard let root = folder else {
      return .missing
    }
    return await Task.detached {
      FolderFiles.status(of: file, in: root)
    }.value
  }

  func delete(_ file: RemoteFile) async throws {
    let root = try chosenFolder()
    try await Task.detached {
      try FolderFiles.delete(file, in: root)
    }.value
  }

  private func chosenFolder() throws -> URL {
    guard let folder else {
      throw FolderRemoteStoreError.noFolderChosen
    }
    return folder
  }

  private static func resolveBookmark(in defaults: UserDefaults) -> URL? {
    guard let bookmark = defaults.data(forKey: bookmarkKey) else {
      return nil
    }
    var isStale = false
    guard let folder = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale) else {
      return nil
    }
    if isStale,
      let fresh = try? FolderFiles.withAccess(to: folder, {
        try folder.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
      })
    {
      defaults.set(fresh, forKey: bookmarkKey)
    }
    return folder
  }
}

enum FolderRemoteStoreError: Error {
  case noFolderChosen
}

/// The file work of `FolderRemoteStore`, off the main thread: security-scoped
/// access to the chosen folder and coordinated writes, so the file provider sees them.
enum FolderFiles {
  static func url(of file: RemoteFile, in root: URL) -> URL {
    file.folder
      .reduce(root) { folder, name in folder.appendingPathComponent(name, isDirectory: true) }
      .appendingPathComponent(file.name)
  }

  static func withAccess<Value>(to root: URL, _ body: () throws -> Value) rethrows -> Value {
    let accessing = root.startAccessingSecurityScopedResource()
    defer {
      if accessing {
        root.stopAccessingSecurityScopedResource()
      }
    }
    return try body()
  }

  static func write(_ pdf: Data, to file: RemoteFile, in root: URL) throws {
    try withAccess(to: root) {
      let target = url(of: file, in: root)
      try coordinateWriting(at: target.deletingLastPathComponent(), options: .forMerging) { folder in
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      }
      try coordinateWriting(at: target, options: .forReplacing) { coordinated in
        try pdf.write(to: coordinated, options: .atomic)
      }
    }
  }

  static func delete(_ file: RemoteFile, in root: URL) throws {
    try withAccess(to: root) {
      try coordinateWriting(at: url(of: file, in: root), options: .forDeleting) { coordinated in
        if FileManager.default.fileExists(atPath: coordinated.path) {
          try FileManager.default.removeItem(at: coordinated)
        }
      }
    }
  }

  static func status(of file: RemoteFile, in root: URL) -> RemoteFileStatus {
    withAccess(to: root) {
      let target = url(of: file, in: root)
      guard FileManager.default.fileExists(atPath: target.path) else {
        return .missing
      }
      let keys: Set<URLResourceKey> = [.isUbiquitousItemKey, .ubiquitousItemIsUploadedKey]
      guard let values = try? target.resourceValues(forKeys: keys), values.isUbiquitousItem == true else {
        return .unconfirmed
      }
      return values.ubiquitousItemIsUploaded == true ? .stored : .pending
    }
  }

  private static func coordinateWriting(
    at url: URL,
    options: NSFileCoordinator.WritingOptions,
    _ body: (URL) throws -> Void
  ) throws {
    var coordinationError: NSError?
    var bodyError: (any Error)?
    NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: options, error: &coordinationError) {
      coordinated in
      do {
        try body(coordinated)
      } catch {
        bodyError = error
      }
    }
    if let coordinationError {
      throw coordinationError
    }
    if let bodyError {
      throw bodyError
    }
  }
}
