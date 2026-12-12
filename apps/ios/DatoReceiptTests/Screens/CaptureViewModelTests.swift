import XCTest
@testable import DatoReceipt

@MainActor
final class CaptureViewModelTests: XCTestCase {
  func testAScannedPageGoesToTheLegibilityCheckInPlaceOfTheScanScreen() async {
    let scanner = FakeScanner()
    let page = TestData.scan()
    scanner.results = [.success(page)]
    let navigation = RecordingNavigation()
    let viewModel = ScanViewModel(target: .newReceipt, scanner: scanner, samplePaper: scanner, navigation: navigation)

    await viewModel.waitForPaper()

    XCTAssertEqual(navigation.calls, [.replaceCurrent(.review(page, .newReceipt))])
  }

  func testAFailedScanStopsAndSaysWhatHappened() async {
    let scanner = FakeScanner()
    scanner.results = [.failure(ScanProblem.paperJam), .success(TestData.scan())]
    let navigation = RecordingNavigation()
    let viewModel = ScanViewModel(target: .newReceipt, scanner: scanner, samplePaper: nil, navigation: navigation)

    await viewModel.waitForPaper()

    XCTAssertTrue(viewModel.scanFailed)
    XCTAssertEqual(viewModel.problem?.message.key, "scan.problem.paperJam")
    XCTAssertEqual(scanner.results.count, 1, "the screen must not start another scan on its own")
    XCTAssertTrue(navigation.calls.isEmpty)
  }

  func testAScannerThatStaysBusySaysSoAndDoesNotBlameAnotherDevice() async {
    let scanner = FakeScanner()
    scanner.results = [.failure(ScanProblem.stillBusy)]
    let viewModel = ScanViewModel(target: .newReceipt, scanner: scanner, samplePaper: nil, navigation: RecordingNavigation())

    await viewModel.waitForPaper()

    XCTAssertEqual(viewModel.problem?.message.key, "scan.problem.stillBusy")
    let czech = LocalizationCatalog.text(forKey: "scan.problem.stillBusy", language: "cs") ?? ""
    let english = LocalizationCatalog.text(forKey: "scan.problem.stillBusy", language: "en") ?? ""
    XCTAssertTrue(czech.contains("zaneprázdněný"), czech)
    XCTAssertFalse(czech.contains("jiné zařízení"), czech)
    XCTAssertTrue(english.contains("busy"), english)
    XCTAssertFalse(english.contains("Another device"), english)
  }

  func testTryingAgainClearsTheProblemAndScansAgain() async {
    let scanner = FakeScanner()
    let page = TestData.scan()
    scanner.results = [.failure(ScanProblem.notReachable), .success(page)]
    let navigation = RecordingNavigation()
    let viewModel = ScanViewModel(target: .newReceipt, scanner: scanner, samplePaper: nil, navigation: navigation)
    await viewModel.waitForPaper()
    XCTAssertEqual(viewModel.problem?.message.key, "scan.problem.notReachable")

    viewModel.retry()
    XCTAssertNil(viewModel.problem)
    XCTAssertEqual(viewModel.attempt, 1)
    await viewModel.waitForPaper()

    XCTAssertEqual(navigation.calls, [.replaceCurrent(.review(page, .newReceipt))])
  }

  func testAnUnexpectedProblemAsksToRestartTheScannerAndPointsToTheDiagnostics() async {
    let scanner = FakeScanner()
    scanner.results = [.failure(FakeFailure.unavailable)]
    let viewModel = ScanViewModel(target: .newReceipt, scanner: scanner, samplePaper: nil, navigation: RecordingNavigation())

    await viewModel.waitForPaper()

    XCTAssertEqual(viewModel.problem?.message.key, "scan.problem.other")
  }

  func testTheStateFollowsTheScanner() {
    let scanner = FakeScanner()
    let viewModel = ScanViewModel(target: .newReceipt, scanner: scanner, samplePaper: nil, navigation: RecordingNavigation())

    XCTAssertEqual(viewModel.stateText.key, "scan.waitingForPaper")
    scanner.activity = .connecting
    XCTAssertEqual(viewModel.stateText.key, "scan.state.connecting")
    scanner.activity = .scanning
    XCTAssertEqual(viewModel.stateText.key, "scan.state.scanning")
  }

  func testTheSampleShortcutShowsOnlyWithASampleScanner() {
    let scanner = FakeScanner()
    let navigation = RecordingNavigation()
    let sample = ScanViewModel(target: .newReceipt, scanner: scanner, samplePaper: scanner, navigation: navigation)
    let real = ScanViewModel(target: .newReceipt, scanner: scanner, samplePaper: nil, navigation: navigation)

    sample.feedSamplePaper()

    XCTAssertTrue(sample.offersSamplePaper)
    XCTAssertFalse(real.offersSamplePaper)
    XCTAssertEqual(scanner.fedSamplePapers, 1)
  }

  func testAcceptingANewScanAsksForTheDescription() {
    let page = TestData.scan()
    let navigation = RecordingNavigation()
    let viewModel = ReviewViewModel(page: page, target: .newReceipt, camera: FakeCamera(), navigation: navigation)

    viewModel.accept()

    XCTAssertEqual(navigation.calls, [.show(.describe(.newReceipt(page)))])
  }

  func testAcceptingAReplacementKeepsTheReceipt() {
    let page = TestData.scan()
    let id = UUID()
    let navigation = RecordingNavigation()
    let viewModel = ReviewViewModel(page: page, target: .replacement(of: id), camera: FakeCamera(), navigation: navigation)

    viewModel.accept()

    XCTAssertEqual(navigation.calls, [.show(.describe(.replacement(of: id, page: page)))])
  }

  func testRescanningGoesBackToTheScannerAndDiscardingLeaves() async {
    let navigation = RecordingNavigation()
    let viewModel = ReviewViewModel(page: TestData.scan(), target: .newReceipt, camera: FakeCamera(), navigation: navigation)

    XCTAssertEqual(viewModel.retakeTitle.key, "review.rescan")
    XCTAssertEqual(viewModel.zoomHint.key, "review.lengthAndZoomHint %lld")
    await viewModel.retake()
    viewModel.discard()

    XCTAssertEqual(navigation.calls, [.replaceCurrent(.scan(.newReceipt)), .goBack])
  }

  func testRetakingAPhotoReplacesItOnTheSameScreen() async {
    let camera = FakeCamera()
    let newPhoto = TestData.photo()
    camera.result = .success(newPhoto)
    let navigation = RecordingNavigation()
    let viewModel = ReviewViewModel(page: TestData.photo(), target: .newReceipt, camera: camera, navigation: navigation)

    XCTAssertEqual(viewModel.retakeTitle.key, "review.retakePhoto")
    XCTAssertEqual(viewModel.zoomHint.key, "review.zoomHint")
    await viewModel.retake()

    XCTAssertEqual(viewModel.page, newPhoto)
    XCTAssertTrue(navigation.calls.isEmpty)
  }
}
