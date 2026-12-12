import XCTest
@testable import DatoReceipt

/// What `ReceiptLibrary` relies on from every storage provider. Each
/// provider's test class runs it against its own setup; a new provider is
/// added by passing these checks and registering it in `App/`.
@MainActor
enum StorageProviderContract {
  static func file(of provider: any StorageProvider) -> RemoteFile {
    RemoteFile(folder: ["Účtenky", "2026", "12"], name: "2026-12-05_18-21_Kava.pdf", providerId: provider.id)
  }

  /// A ready provider: an unknown file is missing; an upload is not left
  /// pending and its status agrees; uploading again replaces; a deleted file is
  /// missing and deleting it again is not a problem.
  static func checkStoring(with provider: any StorageProvider, file: StaticString = #filePath, line: UInt = #line) async throws {
    XCTAssertTrue(provider.isReady, "a provider under the contract starts ready", file: file, line: line)
    var target = Self.file(of: provider)

    let before = await provider.status(of: target)
    XCTAssertEqual(before, .missing, file: file, line: line)

    let first = try await provider.upload(Data("%PDF-1".utf8), to: target)
    XCTAssertNotEqual(first.outcome, .pending, "online and ready, an upload lands", file: file, line: line)
    target.reference = first.reference
    let afterUpload = await provider.status(of: target)
    XCTAssertEqual(afterUpload, first.outcome == .stored ? .stored : .unconfirmed, file: file, line: line)

    let second = try await provider.upload(Data("%PDF-2".utf8), to: target)
    XCTAssertEqual(second.outcome, first.outcome, file: file, line: line)

    guard provider.capabilities.contains(.deletes) else {
      return
    }
    try await provider.delete(target)
    let afterDelete = await provider.status(of: target)
    XCTAssertEqual(afterDelete, .missing, file: file, line: line)
    try await provider.delete(target)
  }

  /// A provider the user signs in to: signing out makes it not ready, and
  /// nothing is reported stored while signed out.
  static func checkSigningOut(of provider: any StorageProvider, file: StaticString = #filePath, line: UInt = #line) async {
    guard provider.capabilities.contains(.needsSignIn) else {
      XCTAssertTrue(provider.isReady, "a provider without sign-in is always ready", file: file, line: line)
      return
    }
    await provider.signOut()
    XCTAssertFalse(provider.isReady, file: file, line: line)
    XCTAssertNil(provider.account, file: file, line: line)
    let status = await provider.status(of: Self.file(of: provider))
    XCTAssertEqual(status, .pending, "signed out, the provider cannot know", file: file, line: line)
    let result = try? await provider.upload(Data("%PDF".utf8), to: Self.file(of: provider))
    XCTAssertNotEqual(result?.outcome, .stored, file: file, line: line)
  }
}

@MainActor
final class FakeStorageProviderContractTests: XCTestCase {
  func testTheTestProviderKeepsTheContract() async throws {
    let provider = FakeStorageProvider()
    try await StorageProviderContract.checkStoring(with: provider)
    await StorageProviderContract.checkSigningOut(of: provider)
  }
}

@MainActor
final class SampleStorageProviderTests: XCTestCase {
  func testTheSampleProvidersKeepTheContract() async throws {
    for provider in [SampleStorageProvider.oneDrive(signedIn: true, connectivity: .online), SampleStorageProvider.onThisPhone()] {
      try await StorageProviderContract.checkStoring(with: provider)
      await StorageProviderContract.checkSigningOut(of: provider)
    }
  }

  func testOfflineTheSampleOneDriveLetsUploadsWait() async throws {
    let provider = SampleStorageProvider.oneDrive(signedIn: true, connectivity: .offline)

    let result = try await provider.upload(Data(), to: StorageProviderContract.file(of: provider))

    XCTAssertEqual(result.outcome, .pending)
  }

  func testTheSampleOneDriveSignsInAtOnce() async throws {
    let provider = SampleStorageProvider.oneDrive(signedIn: false, connectivity: .online)
    XCTAssertFalse(provider.isReady)

    try await provider.signIn()

    XCTAssertTrue(provider.isReady)
    XCTAssertNotNil(provider.account)
  }
}

@MainActor
final class LocalFolderProviderTests: XCTestCase {
  private func makeRoot() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("Documents-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
  }

  func testTheLocalFolderKeepsTheContract() async throws {
    let provider = LocalFolderProvider(root: try makeRoot())
    try await StorageProviderContract.checkStoring(with: provider)
    await StorageProviderContract.checkSigningOut(of: provider)
  }

  /// Acceptance 4: no account; the file lands in `Účtenky/<year>/<month>` of the app's documents.
  func testItWritesIntoReceiptsYearMonthWithoutAnyAccount() async throws {
    let root = try makeRoot()
    let provider = LocalFolderProvider(root: root)
    let file = StorageProviderContract.file(of: provider)

    XCTAssertFalse(provider.capabilities.contains(.needsSignIn))
    let result = try await provider.upload(Data("%PDF-1".utf8), to: file)

    let written = root.appendingPathComponent("Účtenky/2026/12/2026-12-05_18-21_Kava.pdf")
    XCTAssertEqual(try Data(contentsOf: written), Data("%PDF-1".utf8))
    XCTAssertEqual(result.outcome, .stored)
  }

  /// R1: a folder on the same phone is not a copy off the phone, so it is never reported stored.
  func testItDoesNotClaimACopyOffThePhone() {
    let provider = LocalFolderProvider(root: URL(fileURLWithPath: "/tmp"))

    XCTAssertFalse(provider.capabilities.contains(.confirmsStorage))
  }
}
