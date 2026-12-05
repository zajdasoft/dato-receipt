import XCTest
@testable import DatoReceipt

@MainActor
final class SettingsViewModelTests: XCTestCase {
  func testSettingsShowTheScannerTheAccountTheFolderAndTheVersion() {
    let scanner = FakeScanner()
    let remoteStore = FakeRemoteStore()
    let navigation = RecordingNavigation()
    let viewModel = SettingsViewModel(
      scanner: scanner,
      remoteStore: remoteStore,
      fileNaming: TestData.fileNaming,
      appVersion: "0.1.0",
      navigation: navigation
    )

    XCTAssertEqual(viewModel.scannerName, "Epson DS-80W")
    XCTAssertEqual(viewModel.scannerStatus.key, "settings.scanner.connected")
    XCTAssertEqual(viewModel.accountName, "test@example.com")
    XCTAssertEqual(viewModel.folderPattern.key, "settings.oneDrive.folderPattern %@")
    XCTAssertEqual(viewModel.version.key, "settings.version %@")

    scanner.device = nil
    remoteStore.accountName = nil
    XCTAssertNil(viewModel.scannerName)
    XCTAssertNil(viewModel.accountName)

    viewModel.back()
    XCTAssertEqual(navigation.calls, [.goBack])
  }
}
