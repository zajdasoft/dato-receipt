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
}

extension RemoteFile {
  /// "OneDrive › Účtenky › 2026 › 12": the storage's name, then the folders.
  func folderLabel(storageName: String?) -> LocalizedStringResource {
    let path = ([storageName].compactMap { $0 } + folder).joined(separator: " › ")
    return LocalizedStringResource("remote.folder \(path)")
  }
}
