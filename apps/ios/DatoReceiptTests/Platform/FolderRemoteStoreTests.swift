import XCTest
@testable import DatoReceipt

/// Against a plain folder in the simulator, which no file provider uploads:
/// every written file is therefore `unconfirmed`. The OneDrive behaviour is
/// checked on the phone (acceptance 18).
@MainActor
final class FolderRemoteStoreTests: XCTestCase {
  private let file = RemoteFile(folder: ["Účtenky", "2026", "12"], name: "2026-12-05_18-21_Kava.pdf")

  private func makeDefaults() -> UserDefaults {
    let suite = "FolderRemoteStoreTests-\(UUID().uuidString)"
    return UserDefaults(suiteName: suite) ?? .standard
  }

  private func makeFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("OneDrive-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  func testWithoutAFolderNothingCanBeStored() async {
    let store = FolderRemoteStore(defaults: makeDefaults())

    XCTAssertTrue(store.needsFolder)
    XCTAssertNil(store.folderName)
    do {
      _ = try await store.upload(Data("%PDF".utf8), to: file)
      XCTFail("upload without a folder should throw")
    } catch {
      let status = await store.status(of: file)
      XCTAssertEqual(status, .missing)
    }
  }

  func testTheChosenFolderIsRememberedAcrossLaunches() throws {
    let defaults = makeDefaults()
    let folder = try makeFolder()

    try FolderRemoteStore(defaults: defaults).chooseFolder(folder)
    let reopened = FolderRemoteStore(defaults: defaults)

    XCTAssertFalse(reopened.needsFolder)
    XCTAssertEqual(reopened.folderName, folder.lastPathComponent)
  }

  func testUploadWritesIntoReceiptsYearMonthAndDeleteRemovesIt() async throws {
    let folder = try makeFolder()
    let store = FolderRemoteStore(defaults: makeDefaults())
    try store.chooseFolder(folder)

    let outcome = try await store.upload(Data("%PDF-1".utf8), to: file)
    let written = folder.appendingPathComponent("Účtenky/2026/12/2026-12-05_18-21_Kava.pdf")

    XCTAssertEqual(outcome, .unconfirmed)
    XCTAssertEqual(try Data(contentsOf: written), Data("%PDF-1".utf8))
    let statusAfterUpload = await store.status(of: file)
    XCTAssertEqual(statusAfterUpload, .unconfirmed)

    _ = try await store.upload(Data("%PDF-2".utf8), to: file)
    XCTAssertEqual(try Data(contentsOf: written), Data("%PDF-2".utf8))

    try await store.delete(file)
    XCTAssertFalse(FileManager.default.fileExists(atPath: written.path))
    let statusAfterDelete = await store.status(of: file)
    XCTAssertEqual(statusAfterDelete, .missing)
    try await store.delete(file)
  }
}
