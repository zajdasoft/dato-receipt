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
}
