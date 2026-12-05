import Foundation
import Observation

/// Screen 7 · Nastavení: the scanner, the OneDrive account and folder, the version.
@MainActor
@Observable
final class SettingsViewModel {
  private let scanner: any ScannerService
  private let remoteStore: any RemoteStore
  private let fileNaming: any FileNaming
  private let appVersion: String
  private let navigation: any AppNavigation

  init(
    scanner: any ScannerService,
    remoteStore: any RemoteStore,
    fileNaming: any FileNaming,
    appVersion: String,
    navigation: any AppNavigation
  ) {
    self.scanner = scanner
    self.remoteStore = remoteStore
    self.fileNaming = fileNaming
    self.appVersion = appVersion
    self.navigation = navigation
  }

  /// "Epson DS-80W", or `nil` when no scanner is set up.
  var scannerName: String? {
    scanner.device?.fullName
  }

  var scannerConnection: ScannerConnection {
    scanner.connection
  }

  var scannerStatus: LocalizedStringResource {
    switch scanner.connection {
    case .connected:
      LocalizedStringResource("settings.scanner.connected")
    case .searching:
      LocalizedStringResource("settings.scanner.searching")
    case .notConnected:
      LocalizedStringResource("settings.scanner.notConnected")
    }
  }

  /// The signed-in OneDrive account, or `nil` when nobody is signed in.
  var accountName: String? {
    remoteStore.accountName
  }

  /// "Účtenky › rok › měsíc": the root folder from the file naming, then the pattern.
  var folderPattern: LocalizedStringResource {
    let root = fileNaming.folder(for: Date()).first ?? ""
    return LocalizedStringResource("settings.oneDrive.folderPattern \(root)")
  }

  var version: LocalizedStringResource {
    LocalizedStringResource("settings.version \(appVersion)")
  }

  /// Joining another scanner comes with the Wi-Fi setup (#7); until then the row does nothing.
  func connectAnotherScanner() {}

  /// Signing in and out comes with the OneDrive ticket; until then the button does nothing.
  func signOut() {}

  func back() {
    navigation.goBack()
  }
}
