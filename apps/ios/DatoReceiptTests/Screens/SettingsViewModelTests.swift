import XCTest
@testable import DatoReceipt

@MainActor
final class SettingsViewModelTests: XCTestCase {
  private func makeViewModel(
    scanner: FakeScanner = FakeScanner(),
    fixture: LibraryFixture = LibraryFixture(),
    navigation: RecordingNavigation = RecordingNavigation()
  ) -> SettingsViewModel {
    SettingsViewModel(
      scanner: scanner,
      storageChoice: StorageChoiceViewModel(storage: fixture.storage, fileNaming: TestData.fileNaming),
      appVersion: "0.2.0",
      navigation: navigation
    )
  }

  func testSettingsShowTheScannerTheStorageAndTheVersion() {
    let navigation = RecordingNavigation()
    let fixture = LibraryFixture()
    let viewModel = makeViewModel(fixture: fixture, navigation: navigation)

    XCTAssertEqual(viewModel.scannerName, "Epson DS-80W")
    XCTAssertEqual(viewModel.scannerStatus.key, "settings.scanner.connected")
    XCTAssertEqual(viewModel.storageChoice.options.map(\.id), [fixture.provider.id])
    XCTAssertEqual(viewModel.storageChoice.activeLocation?.key, "settings.storage.location %@")
    XCTAssertEqual(viewModel.version.key, "settings.version %@")

    viewModel.back()
    XCTAssertEqual(navigation.calls, [.goBack])
  }

  func testAScannerNotYetSupportedSaysComingSoon() {
    let scanner = FakeScanner()
    scanner.connection = .notYetSupported

    XCTAssertEqual(makeViewModel(scanner: scanner).scannerStatus.key, "settings.scanner.notYetSupported")
  }

  func testTheScannerAddressCanBeChanged() async {
    let scanner = FakeScanner()
    let viewModel = makeViewModel(scanner: scanner)
    XCTAssertEqual(viewModel.addressDraft, "192.168.223.1")

    viewModel.addressDraft = "10.0.0.9"
    await viewModel.saveAddress()

    XCTAssertEqual(scanner.address, "10.0.0.9")
    XCTAssertEqual(scanner.connectionChecks, 1)
  }

  func testWithoutAScanThereIsNothingToShare() {
    let viewModel = makeViewModel()

    XCTAssertNil(viewModel.diagnosticsFile)
    XCTAssertEqual(viewModel.diagnosticsSummary.key, "settings.diagnostics.none")
  }

  func testAnUnfinishedScanCanBeShared() {
    let scanner = FakeScanner()
    let file = URL(fileURLWithPath: "/tmp/scanner-diagnostics.txt")
    scanner.diagnostics = ScannerDiagnostics(file: file, recordedAt: TestData.saturdayEvening, outcome: .problem(.paperJam))
    let viewModel = makeViewModel(scanner: scanner)

    XCTAssertEqual(viewModel.diagnosticsFile, file)
    XCTAssertEqual(viewModel.diagnosticsSummary.key, "settings.diagnostics.unfinished %@")
  }

  func testTheNotReachableStateIsShown() {
    let scanner = FakeScanner()
    scanner.connection = .notConnected

    XCTAssertEqual(makeViewModel(scanner: scanner).scannerStatus.key, "settings.scanner.notConnected")
  }
}
