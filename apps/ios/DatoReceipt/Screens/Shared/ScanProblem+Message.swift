import Foundation

extension ScanProblem {
  /// What happened and what to do, in words for someone holding a receipt.
  var message: LocalizedStringResource {
    switch self {
    case .notReachable:
      LocalizedStringResource("scan.problem.notReachable")
    case .connectionLost:
      LocalizedStringResource("scan.problem.connectionLost")
    case .busy:
      LocalizedStringResource("scan.problem.busy")
    case .stillBusy:
      LocalizedStringResource("scan.problem.stillBusy")
    case .noPaper:
      LocalizedStringResource("scan.problem.noPaper")
    case .paperJam:
      LocalizedStringResource("scan.problem.paperJam")
    case .coverOpen:
      LocalizedStringResource("scan.problem.coverOpen")
    case .cancelledOnScanner:
      LocalizedStringResource("scan.problem.cancelledOnScanner")
    case .unsupported, .scannerTrouble, .unreadable:
      LocalizedStringResource("scan.problem.other")
    }
  }
}

extension ScannerActivity {
  /// "Připojuji se ke skeneru…", "Skener čeká na papír", "Skenuji…".
  var label: LocalizedStringResource {
    switch self {
    case .connecting:
      LocalizedStringResource("scan.state.connecting")
    case .idle, .waitingForPaper:
      LocalizedStringResource("scan.waitingForPaper")
    case .scanning:
      LocalizedStringResource("scan.state.scanning")
    }
  }
}
