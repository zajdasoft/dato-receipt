import Foundation
@testable import DatoReceipt

@MainActor
final class FakePDFComposer: PDFComposer {
  var failsToCompose = false
  private(set) var composedDescriptions: [String] = []

  func composePDF(of page: ScannedPage, purchaseDescription: String) async throws -> Data {
    if failsToCompose {
      throw FakeFailure.unavailable
    }
    composedDescriptions.append(purchaseDescription)
    return Data(purchaseDescription.utf8)
  }
}

@MainActor
final class FakeScanner: ScannerService, SamplePaperFeeding {
  var device: ScannerDevice? = ScannerDevice(maker: "Epson", model: "DS-80W")
  var connection: ScannerConnection = .connected
  var activity: ScannerActivity = .idle
  var address = "192.168.223.1"
  var manualAddress: String?
  var diagnostics: ScannerDiagnostics?
  /// What the next calls of `scan()` return, in order; when empty, `scan()` fails with `CancellationError`.
  var results: [Result<ScannedPage, any Error>] = []
  private(set) var fedSamplePapers = 0
  /// The search of every connection check, in order.
  private(set) var searches: [ScannerSearch] = []

  func scan() async throws -> ScannedPage {
    guard !results.isEmpty else {
      throw CancellationError()
    }
    return try results.removeFirst().get()
  }

  var connectionChecks: Int {
    searches.count
  }

  func checkConnection(_ search: ScannerSearch) async {
    searches.append(search)
  }

  func changeAddress(_ address: String) {
    let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
    manualAddress = trimmed.isEmpty ? nil : trimmed
    self.address = manualAddress ?? self.address
  }

  func feedSamplePaper() {
    fedSamplePapers += 1
  }
}

@MainActor
final class FakeCamera: CameraCapture {
  var result: Result<ScannedPage?, any Error> = .success(TestData.photo())

  func capturePhoto() async throws -> ScannedPage? {
    try result.get()
  }
}
