import Foundation

extension UploadState {
  /// "Nahrává se…", "Uloženo", "Čeká na nahrání".
  var label: LocalizedStringResource {
    switch self {
    case .uploading:
      LocalizedStringResource("upload.state.uploading")
    case .uploaded:
      LocalizedStringResource("upload.state.uploaded")
    case .waitingForUpload:
      LocalizedStringResource("upload.state.waitingForUpload")
    }
  }
}

extension RemoteFile {
  /// "OneDrive › Účtenky › 2026 › 12"
  var folderLabel: LocalizedStringResource {
    let path = folder.joined(separator: " › ")
    return LocalizedStringResource("remote.folder \(path)")
  }
}
