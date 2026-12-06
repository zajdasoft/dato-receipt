import Foundation
import Observation

/// Screen 2 · Skenování: waits for paper; the scan starts on its own. After a
/// problem it stops and says what happened until the user tries again.
@MainActor
@Observable
final class ScanViewModel {
  private(set) var problem: ScanProblem?
  /// Counts "Zkusit znovu"; the screen starts a new scan whenever it changes.
  private(set) var attempt = 0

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

  var activity: ScannerActivity {
    scanner.activity
  }

  /// "Skener čeká na papír", "Skenuji…".
  var stateText: LocalizedStringResource {
    scanner.activity.label
  }

  var scanFailed: Bool {
    problem != nil
  }

  /// One scan: waits for paper and opens the legibility check, or stops with
  /// the problem. Nothing starts again until `retry()`.
  func waitForPaper() async {
    problem = nil
    do {
      let page = try await scanner.scan()
      navigation.replaceCurrent(with: .review(page, target))
    } catch is CancellationError {
      return
    } catch let problem as ScanProblem {
      self.problem = problem
    } catch {
      problem = .unreadable
    }
  }

  /// "Zkusit znovu": clears the problem and lets the screen scan again.
  func retry() {
    problem = nil
    attempt += 1
  }

  func feedSamplePaper() {
    samplePaper?.feedSamplePaper()
  }

  func cancel() {
    navigation.goBack()
  }
}
