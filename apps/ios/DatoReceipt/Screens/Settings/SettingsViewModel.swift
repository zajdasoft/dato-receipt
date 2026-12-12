import Foundation
import Observation

/// Screen 7 · Nastavení: the scanner, the OneDrive folder, the version.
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
    case .notYetSupported:
      LocalizedStringResource("settings.scanner.notYetSupported")
    }
  }

  /// "OneDrive › Účtenky › rok › měsíc": the chosen folder, the root the file naming adds, the pattern.
  /// `nil` until a folder is chosen.
  var folderPattern: LocalizedStringResource? {
    guard let folderName = remoteStore.folderName else {
      return nil
    }
    let root = fileNaming.folder(for: Date()).first ?? ""
    let path = [folderName, root].joined(separator: " › ")
    return LocalizedStringResource("settings.oneDrive.folderPattern \(path)")
  }

  /// "Vybrat" before a folder is chosen, "Změnit" after.
  var folderButtonTitle: LocalizedStringResource {
    remoteStore.folderName == nil
      ? LocalizedStringResource("settings.oneDrive.chooseFolder")
      : LocalizedStringResource("settings.oneDrive.changeFolder")
  }

  /// Whether the system folder picker is up.
  var isChoosingFolder = false
  private(set) var folderFailed = false

  func chooseFolder() {
    folderFailed = false
    isChoosingFolder = true
  }

  /// The picker's answer (`nil` when the choice could not be opened).
  func folderChosen(_ folder: URL?) {
    do {
      guard let folder else {
        throw FolderChoiceError.unreadable
      }
      try remoteStore.chooseFolder(folder)
    } catch {
      folderFailed = true
    }
  }

  var version: LocalizedStringResource {
    LocalizedStringResource("settings.version \(appVersion)")
  }

  func back() {
    navigation.goBack()
  }
}
