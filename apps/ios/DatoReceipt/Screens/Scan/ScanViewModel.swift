import Foundation
import Observation

/// Screen 2 · Skenování: waits for paper; the scan starts on its own.
@MainActor
@Observable
final class ScanViewModel {
  /// How long the screen waits before asking the scanner again after a problem.
  static let standardRetryDelay: Duration = .seconds(2)

  private(set) var problem: ScanProblem?

  private let target: CaptureTarget
  private let scanner: any ScannerService
  private let samplePaper: (any SamplePaperFeeding)?
  private let navigation: any AppNavigation
  private let retryDelay: Duration

  init(
    target: CaptureTarget,
    scanner: any ScannerService,
    samplePaper: (any SamplePaperFeeding)?,
    navigation: any AppNavigation,
    retryDelay: Duration = ScanViewModel.standardRetryDelay
  ) {
    self.target = target
    self.scanner = scanner
    self.samplePaper = samplePaper
    self.navigation = navigation
    self.retryDelay = retryDelay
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

  /// The problem to show: a connection problem goes once the scanner answers
  /// again; a paper problem stays until the next scan starts.
  var visibleProblem: ScanProblem? {
    guard let problem else {
      return nil
    }
    switch scanner.activity {
    case .scanning:
      return nil
    case .waitingForPaper where problem.isAboutTheConnection:
      return nil
    case .idle, .connecting, .waitingForPaper:
      return problem
    }
  }

  var scanFailed: Bool {
    visibleProblem != nil
  }

  /// Waits for paper until a page arrives or the screen goes away. After a
  /// problem the screen says what happened and the scanner waits again.
  func waitForPaper() async {
    while !Task.isCancelled {
      do {
        let page = try await scanner.scan()
        navigation.replaceCurrent(with: .review(page, target))
        return
      } catch is CancellationError {
        return
      } catch let problem as ScanProblem {
        self.problem = problem
      } catch {
        problem = .unreadable
      }
      try? await Task.sleep(for: retryDelay)
    }
  }

  func feedSamplePaper() {
    samplePaper?.feedSamplePaper()
  }

  func cancel() {
    navigation.goBack()
  }
}
