import Foundation

/// One place receipts are stored: OneDrive, a folder on the phone, and later
/// iCloud Drive, Google Drive, Dropbox or WebDAV. The app talks to the one the
/// user chose through `ReceiptLibrary` and decides by `capabilities`, never by
/// which provider it is. A new place is a new type conforming to this
/// protocol, passing `StorageProviderContract`, registered in `App/`.
/// Provider-specific types (tokens, Graph items) never leave the provider.
@MainActor
protocol StorageProvider: AnyObject {
  /// Stable: saved with every receipt and as the user's choice.
  var id: StorageProviderID { get }
  /// "OneDrive", "Na mém iPhonu".
  var name: LocalizedStringResource { get }
  /// An SF Symbol shown next to the name.
  var symbolName: String { get }
  var capabilities: StorageCapabilities { get }
  /// Whether files can be stored now without asking the user (signed in).
  var isReady: Bool { get }
  /// The signed-in account, e.g. "jana@firma.cz"; `nil` while signed out or without accounts.
  var account: String? { get }
  /// The line under the name in Nastavení: the account, "Nepřihlášeno", or where the files go.
  var summary: LocalizedStringResource { get }

  /// Asks the user to sign in and returns once signed in; throws
  /// `StorageSignInError.cancelled` when the user closes it.
  func signIn() async throws

  /// Signs out and forgets every credential.
  func signOut() async

  /// Stores the PDF at `file` (folders are created as needed), replacing a
  /// file of that name. Throws when it cannot be done now (offline, signed
  /// out); the receipt then waits and is uploaded again later.
  func upload(_ pdf: Data, to file: RemoteFile) async throws -> UploadResult

  /// What the provider knows about the file now; `.pending` when it cannot ask.
  /// A provider that answers uploads with a reference reports `.stored` only
  /// for the file that reference names, never for another file at the path.
  func status(of file: RemoteFile) async -> RemoteFileStatus

  /// Removes the file; a file that is not there counts as removed.
  func delete(_ file: RemoteFile) async throws
}
