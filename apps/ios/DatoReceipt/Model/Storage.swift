import Foundation

/// Which storage provider: `onedrive`, `local`, … Persisted with every
/// receipt and as the user's choice, so it never changes once shipped.
struct StorageProviderID: RawRepresentable, Hashable, Sendable, Codable {
  let rawValue: String

  init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// What a storage provider can do; screens and `ReceiptLibrary` decide by
/// these, never by which provider it is.
struct StorageCapabilities: OptionSet, Hashable, Sendable {
  let rawValue: Int

  /// The user signs in before anything can be stored (OneDrive, Google Drive, Dropbox, WebDAV).
  static let needsSignIn = StorageCapabilities(rawValue: 1 << 0)
  /// A stored file is confirmed off the phone, so the receipt may show as
  /// stored (R1). Without it a receipt is never shown as stored.
  static let confirmsStorage = StorageCapabilities(rawValue: 1 << 1)
  /// Files can be deleted. A rename stores the new file and deletes the old
  /// one, so without this the old file stays.
  static let deletes = StorageCapabilities(rawValue: 1 << 2)
}

/// What a provider answered to an upload: the outcome and its own id for the file.
struct UploadResult: Hashable, Sendable {
  let outcome: UploadOutcome
  /// The provider's id for the stored file, when it has one.
  let reference: String?
}

/// Signing in to a storage provider did not complete.
enum StorageSignInError: Error, Equatable {
  /// The user closed the sign-in.
  case cancelled
}
