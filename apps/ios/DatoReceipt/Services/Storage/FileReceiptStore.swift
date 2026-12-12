import Foundation
import Observation

/// The history on the phone: `index.json` with every receipt, one
/// `<id>.pdf` per receipt and `remote-deletes.json` with the remote deletes
/// still to run, in a folder of its own (Application Support in the
/// app). Every write goes to a temporary file that then replaces the old one,
/// so a power cut leaves the old or the new version, never half of one (R2).
@MainActor
@Observable
final class FileReceiptStore: ReceiptStore {
  private(set) var receipts: [Receipt] = []
  private(set) var pendingRemoteDeletes: [RemoteFile] = []
  @ObservationIgnored private let folder: URL
  @ObservationIgnored private let fileManager = FileManager.default

  /// Opens the history in `folder`, creating the folder when it is missing.
  /// An index that cannot be read is moved aside, never overwritten.
  init(folder: URL) throws {
    self.folder = folder
    try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
    receipts = try loadIndex()
    pendingRemoteDeletes = try loadRemoteDeletes()
  }

  /// `Application Support/Receipts`.
  static func applicationSupportFolder() throws -> URL {
    try FileManager.default
      .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent("Receipts", isDirectory: true)
  }

  func receipt(id: Receipt.ID) -> Receipt? {
    receipts.first { $0.id == id }
  }

  func save(_ receipt: Receipt) async throws {
    var updated = receipts.filter { $0.id != receipt.id }
    updated.append(receipt)
    updated.sort { $0.createdAt > $1.createdAt }
    try writeIndex(updated)
    receipts = updated
  }

  func savePDF(_ pdf: Data, of id: Receipt.ID) async throws {
    try pdf.write(to: pdfURL(of: id), options: .atomic)
  }

  func pdfFile(of id: Receipt.ID) -> URL? {
    let url = pdfURL(of: id)
    return fileManager.fileExists(atPath: url.path) ? url : nil
  }

  func delete(id: Receipt.ID) async throws {
    let updated = receipts.filter { $0.id != id }
    try writeIndex(updated)
    receipts = updated
    if let file = pdfFile(of: id) {
      try fileManager.removeItem(at: file)
    }
  }

  func savePendingRemoteDeletes(_ files: [RemoteFile]) async throws {
    try Self.encoder.encode(files).write(to: remoteDeletesURL, options: .atomic)
    pendingRemoteDeletes = files
  }

  private var remoteDeletesURL: URL {
    folder.appendingPathComponent("remote-deletes.json")
  }

  /// A list that cannot be read is moved aside, like the index.
  private func loadRemoteDeletes() throws -> [RemoteFile] {
    guard let data = fileManager.contents(atPath: remoteDeletesURL.path) else {
      return []
    }
    do {
      return try Self.decoder.decode([RemoteFile].self, from: data)
    } catch {
      let aside = folder.appendingPathComponent("remote-deletes-unreadable-\(UUID().uuidString).json")
      try fileManager.moveItem(at: remoteDeletesURL, to: aside)
      return []
    }
  }

  private var indexURL: URL {
    folder.appendingPathComponent("index.json")
  }

  private func pdfURL(of id: Receipt.ID) -> URL {
    folder.appendingPathComponent("\(id.uuidString).pdf")
  }

  private func loadIndex() throws -> [Receipt] {
    guard let data = fileManager.contents(atPath: indexURL.path) else {
      return []
    }
    do {
      return try Self.decoder.decode([Receipt].self, from: data).sorted { $0.createdAt > $1.createdAt }
    } catch {
      let aside = folder.appendingPathComponent("index-unreadable-\(UUID().uuidString).json")
      try fileManager.moveItem(at: indexURL, to: aside)
      return []
    }
  }

  private func writeIndex(_ receipts: [Receipt]) throws {
    try Self.encoder.encode(receipts).write(to: indexURL, options: .atomic)
  }

  private static var encoder: JSONEncoder {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return encoder
  }

  private static var decoder: JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }
}
