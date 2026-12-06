import DesignSystem
import SwiftUI

/// A receipt's upload state as the design shows it: work still running on a
/// tinted pill, the rest as coloured text.
struct UploadStateBadge: View {
  let state: UploadState

  var body: some View {
    switch state {
    case .uploading:
      StatusBadge(Text(state.label), tone: .inProgress, highlighted: true)
    case .uploaded:
      StatusBadge(Text(state.label), tone: .success)
    case .waitingForUpload, .unconfirmed:
      StatusBadge(Text(state.label), tone: .attention)
    }
  }
}

extension ScannerConnection {
  /// The dot shown in front of the scanner state.
  var indicator: ScannerIndicator {
    switch self {
    case .connected:
      .ready
    case .searching:
      .busy
    case .notConnected, .notYetSupported:
      .off
    }
  }
}
