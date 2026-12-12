import DesignSystem
import SwiftUI

/// A receipt's upload state as the design shows it: work still running on a
/// tinted pill, the rest as coloured text.
/// Waiting for a sign-in reads differently from waiting for a connection.
struct UploadStateBadge: View {
  let state: UploadState
  var waitsForSignIn = false

  var body: some View {
    let label = Text(state.label(waitsForSignIn: waitsForSignIn))
    switch state {
    case .uploading where !waitsForSignIn:
      StatusBadge(label, tone: .inProgress, highlighted: true)
    case .uploaded:
      StatusBadge(label, tone: .success)
    case .uploading, .waitingForUpload, .unconfirmed:
      StatusBadge(label, tone: .attention)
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
    case .notConnected:
      .off
    }
  }
}
