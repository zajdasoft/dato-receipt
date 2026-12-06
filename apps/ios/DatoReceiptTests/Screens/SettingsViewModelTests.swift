import XCTest
@testable import DatoReceipt

@MainActor
final class SettingsViewModelTests: XCTestCase {
  private func makeViewModel(
    scanner: FakeScanner = FakeScanner(),
    remoteStore: FakeRemoteStore = FakeRemoteStore(),
    navigation: RecordingNavigation = RecordingNavigation()
  ) -> SettingsViewModel {
    SettingsViewModel(
      scanner: scanner,
      remoteStore: remoteStore,
      fileNaming: TestData.fileNaming,
      appVersion: "0.2.0",
      navigation: navigation
    )
  }

  func testSettingsShowTheScannerTheFolderAndTheVersion() {
    let navigation = RecordingNavigation()
    let viewModel = makeViewModel(navigation: navigation)

    XCTAssertEqual(viewModel.scannerName, "Epson DS-80W")
    XCTAssertEqual(viewModel.scannerStatus.key, "settings.scanner.connected")
    XCTAssertEqual(viewModel.folderPattern?.key, "settings.oneDrive.folderPattern %@")
    XCTAssertEqual(viewModel.folderButtonTitle.key, "settings.oneDrive.changeFolder")
    XCTAssertEqual(viewModel.version.key, "settings.version %@")

    viewModel.back()
    XCTAssertEqual(navigation.calls, [.goBack])
  }

  func testAScannerNotYetSupportedSaysComingSoon() {
    let scanner = FakeScanner()
    scanner.connection = .notYetSupported

    XCTAssertEqual(makeViewModel(scanner: scanner).scannerStatus.key, "settings.scanner.notYetSupported")
  }

  func testWithoutAFolderSettingsOfferToChooseOne() {
    let remoteStore = FakeRemoteStore()
    remoteStore.folderName = nil
    remoteStore.needsFolder = true
    let viewModel = makeViewModel(remoteStore: remoteStore)

    XCTAssertNil(viewModel.folderPattern)
    XCTAssertEqual(viewModel.folderButtonTitle.key, "settings.oneDrive.chooseFolder")
    viewModel.chooseFolder()
    XCTAssertTrue(viewModel.isChoosingFolder)

    let folder = URL(fileURLWithPath: "/OneDrive/Dokumenty", isDirectory: true)
    viewModel.folderChosen(folder)
    XCTAssertEqual(remoteStore.chosenFolders, [folder])
    XCTAssertEqual(viewModel.folderButtonTitle.key, "settings.oneDrive.changeFolder")
  }

  func testAnUnusableFolderSaysSo() {
    let remoteStore = FakeRemoteStore()
    remoteStore.failsToChooseFolder = true
    let viewModel = makeViewModel(remoteStore: remoteStore)

    viewModel.folderChosen(URL(fileURLWithPath: "/nowhere"))
    XCTAssertTrue(viewModel.folderFailed)

    viewModel.folderChosen(nil)
    XCTAssertTrue(viewModel.folderFailed)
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
