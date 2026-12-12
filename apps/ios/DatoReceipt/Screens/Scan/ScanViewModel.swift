import Foundation
import Observation

/// Screen 2 · Skenování: waits for paper; the scan starts on its own.
@MainActor
@Observable
final class ScanViewModel {
  private(set) var scanFailed = false

  private let target: CaptureTarget
  private let scanner: any ScannerService
  private let samplePaper: (any SamplePaperFeeding)?
  private let navigation: any AppNavigation

  init(
    target: CaptureTarget,
    scanner: any ScannerService,
    samplePaper: (any SamplePaperFeeding)?,
    navigation: any AppNavigation
  ) {
    self.target = target
    self.scanner = scanner
    self.samplePaper = samplePaper
    self.navigation = navigation
  }

  /// Whether the screen offers the sample shortcut "show what happens after inserting".
  var offersSamplePaper: Bool {
    samplePaper != nil
  }

  /// Waits for paper until a page arrives or the screen goes away. A failed
  /// scan is reported and the scanner waits for the paper again.
  func waitForPaper() async {
    while !Task.isCancelled {
      do {
        let page = try await scanner.scan()
        navigation.replaceCurrent(with: .review(page, target))
        return
      } catch is CancellationError {
        return
      } catch {
        scanFailed = true
        try? await Task.sleep(for: .seconds(1))
      }
    }
  }

  func feedSamplePaper() {
    samplePaper?.feedSamplePaper()
  }

  func cancel() {
    navigation.goBack()
  }
}
