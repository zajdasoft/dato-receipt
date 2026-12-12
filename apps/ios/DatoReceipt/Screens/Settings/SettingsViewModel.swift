import Foundation
import Observation

/// Screen 7 · Nastavení: the scanner and its address (found automatically
/// unless one is typed), Úložiště (one storage, signing in and out, its
/// folder template), the scanner diagnostics, the version.
@MainActor
@Observable
final class SettingsViewModel {
  /// Úložiště.
  let storageChoice: StorageChoiceViewModel
  private let scanner: any ScannerService
  private let appVersion: String
  private let navigation: any AppNavigation

  init(
    scanner: any ScannerService,
    storageChoice: StorageChoiceViewModel,
    appVersion: String,
    navigation: any AppNavigation
  ) {
    self.scanner = scanner
    self.storageChoice = storageChoice
    self.appVersion = appVersion
    self.navigation = navigation
    addressDraft = scanner.manualAddress ?? ""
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

  /// The address field, empty while the scanner is found automatically; saved with `saveAddress()`.
  var addressDraft: String

  /// The line under the address: typed, found at an address, or being looked for.
  var addressHint: LocalizedStringResource {
    if scanner.manualAddress != nil {
      return LocalizedStringResource("settings.scanner.addressHint.manual")
    }
    if scanner.connection == .connected {
      return LocalizedStringResource("settings.scanner.addressHint.found \(scanner.address)")
    }
    return LocalizedStringResource("settings.scanner.addressHint.automatic")
  }

  /// Uses the typed address; an empty field goes back to finding the scanner automatically.
  func saveAddress() async {
    scanner.changeAddress(addressDraft)
    addressDraft = scanner.manualAddress ?? ""
    await scanner.checkConnection(.full)
  }

  /// Asks every few seconds whether the scanner answers, while the screen shows:
  /// everywhere as it appears, then periodically.
  func keepScannerStatusFresh() async {
    var search = ScannerSearch.full
    while !Task.isCancelled {
      await scanner.checkConnection(search)
      search = .periodic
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

  var version: LocalizedStringResource {
    LocalizedStringResource("settings.version \(appVersion)")
  }

  func back() {
    navigation.goBack()
  }
}
