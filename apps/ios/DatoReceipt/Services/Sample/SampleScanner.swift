import Foundation
import Observation

/// A connected Epson DS-80W that scans when `feedSamplePaper()` is called.
@MainActor
@Observable
final class SampleScanner: ScannerService, SamplePaperFeeding {
  private(set) var device: ScannerDevice?
  private(set) var connection: ScannerConnection
  @ObservationIgnored private var waitingScan: CheckedContinuation<ScannedPage, any Error>?
  @ObservationIgnored private let now: () -> Date

  init(
    device: ScannerDevice? = ScannerDevice(maker: "Epson", model: "DS-80W"),
    connection: ScannerConnection = .connected,
    now: @escaping () -> Date = Date.init
  ) {
    self.device = device
    self.connection = connection
    self.now = now
  }

  func scan() async throws -> ScannedPage {
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        waitingScan?.resume(throwing: CancellationError())
        waitingScan = continuation
      }
    } onCancel: {
      Task { @MainActor in
        self.cancelWaitingScan()
      }
    }
  }

  func feedSamplePaper() {
    let page = ScannedPage(id: UUID(), source: .scanner, capturedAt: now(), lengthInCentimetres: 33)
    waitingScan?.resume(returning: page)
    waitingScan = nil
  }

  private func cancelWaitingScan() {
    waitingScan?.resume(throwing: CancellationError())
    waitingScan = nil
  }
}
