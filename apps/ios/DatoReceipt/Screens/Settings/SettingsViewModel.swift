import Foundation
import Observation

/// Screen 7 · Nastavení: the scanner and its address, the scanner
/// diagnostics, the OneDrive folder, the version.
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
    addressDraft = scanner.address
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

  /// The address field; saved with `saveAddress()`.
  var addressDraft: String

  /// Uses the edited address; an empty field goes back to the current one.
  func saveAddress() async {
    scanner.changeAddress(addressDraft)
    addressDraft = scanner.address
    await scanner.checkConnection()
  }

  /// Asks every few seconds whether the scanner answers, while the screen shows.
  func keepScannerStatusFresh() async {
    while !Task.isCancelled {
      await scanner.checkConnection()
      try? await Task.sleep(for: .seconds(5))
    }
  }

  /// The file to share from "Diagnostika skeneru", once a scan has been tried.
  var diagnosticsFile: URL? {
    scanner.diagnostics?.file
  }

  /// "Poslední skenování 7. 12. 10:41 · nedokončeno", or that nothing was scanned yet.
  var diagnosticsSummary: LocalizedStringResource {
    guard let diagnostics = scanner.diagnostics else {
      return LocalizedStringResource("settings.diagnostics.none")
    }
    let when = diagnostics.recordedAt.formatted(date: .abbreviated, time: .shortened)
    switch diagnostics.outcome {
    case .scanned:
      return LocalizedStringResource("settings.diagnostics.scanned \(when)")
    case .cancelled:
      return LocalizedStringResource("settings.diagnostics.cancelled \(when)")
    case .problem:
      return LocalizedStringResource("settings.diagnostics.unfinished \(when)")
    case nil:
      return LocalizedStringResource("settings.diagnostics.earlier \(when)")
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
