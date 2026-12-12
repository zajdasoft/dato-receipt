import Foundation

extension UploadState {
  /// "Nahrává se…", "Uloženo", "Čeká na nahrání", "Ve složce".
  var label: LocalizedStringResource {
    switch self {
    case .uploading:
      LocalizedStringResource("upload.state.uploading")
    case .uploaded:
      LocalizedStringResource("upload.state.uploaded")
    case .waitingForUpload:
      LocalizedStringResource("upload.state.waitingForUpload")
    case .unconfirmed:
      LocalizedStringResource("upload.state.unconfirmed")
    }
  }

  /// The label, with "Čeká na přihlášení" for an upload that waits only for a sign-in.
  func label(waitsForSignIn: Bool) -> LocalizedStringResource {
    guard waitsForSignIn, self == .uploading || self == .waitingForUpload else {
      return label
    }
    return LocalizedStringResource("upload.state.waitingForSignIn")
  }
}

extension RemoteFile {
  /// "OneDrive › Účtenky › 2026 › 12": the storage's name, then the folders.
  func folderLabel(storageName: String?) -> LocalizedStringResource {
    let path = ([storageName].compactMap { $0 } + folder).joined(separator: " › ")
    return LocalizedStringResource("remote.folder \(path)")
  }
}
