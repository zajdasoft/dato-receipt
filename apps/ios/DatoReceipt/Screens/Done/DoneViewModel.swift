import Foundation
import Observation

/// Screen 5 · Uloženo. Shows the storage state only: "Uloženo na OneDrive"
/// once a provider that confirms a copy off the phone confirmed this version
/// (R1; `ReceiptLibrary` applies the capability), otherwise on the phone and
/// waiting — for a connection, or for a sign-in, which it offers. The screen
/// keeps asking while it shows, so the message turns when the upload lands.
@MainActor
@Observable
final class DoneViewModel {
  private(set) var outcome: UploadOutcome
  let storageChoice: StorageChoiceViewModel

  private var receipt: Receipt
  private let library: ReceiptLibrary
  private let navigation: any AppNavigation

  init(
    saved: SavedReceipt,
    library: ReceiptLibrary,
    storageChoice: StorageChoiceViewModel,
    navigation: any AppNavigation
  ) {
    receipt = saved.receipt
    self.library = library
    self.storageChoice = storageChoice
    self.navigation = navigation
    outcome = saved.outcome
  }

  /// "Naskenovat další".
  var captureAnotherTitle: LocalizedStringResource {
    LocalizedStringResource("done.scanAnother")
  }

  /// Confirmed stored off the phone by its provider.
  var isStored: Bool {
    outcome == .stored
  }

  /// Waiting only because the receipt's provider is signed out; Přihlásit shows.
  var waitsForSignIn: Bool {
    outcome == .pending && library.waitsForSignIn(receipt)
  }

  var title: LocalizedStringResource {
    switch outcome {
    case .stored:
      if let storageName {
        return LocalizedStringResource("done.storedTo.title \(storageName)")
      }
      return LocalizedStringResource("done.stored.title")
    case .pending:
      return LocalizedStringResource("done.waiting.title")
    case .unconfirmed:
      return LocalizedStringResource("done.unconfirmed.title")
    }
  }

  var message: LocalizedStringResource {
    switch outcome {
    case .stored:
      return LocalizedStringResource("done.stored.message")
    case .pending:
      if waitsForSignIn, let storageName {
        return LocalizedStringResource("done.signedOut.message \(storageName)")
      }
      return LocalizedStringResource("done.waiting.message")
    case .unconfirmed:
      return LocalizedStringResource("done.unconfirmed.message")
    }
  }

  var purchaseDescription: String {
    receipt.purchaseDescription
  }

  /// "OneDrive › Účtenky › 2026 › 12".
  var location: LocalizedStringResource {
    receipt.remoteFile.folderLabel(storageName: storageName)
  }

  private var storageName: String? {
    library.provider(of: receipt).map { String(localized: $0.name) }
  }

  /// Asks the storage once and takes over its answer.
  func refreshOutcome() async {
    if let current = await library.refreshUpload(of: receipt.id) {
      receipt = current
      outcome = UploadOutcome(current.uploadState)
    }
  }

  /// Přihlásit: signs in to the receipt's provider, then uploads straight away.
  func signIn() async {
    guard let providerId = receipt.remoteFile.providerId else {
      return
    }
    await storageChoice.signIn(providerId)
    await refreshOutcome()
  }

  /// Keeps asking every two seconds until the upload is confirmed or the screen goes away.
  func followUpload() async {
    while outcome != .stored && !Task.isCancelled {
      try? await Task.sleep(for: .seconds(2))
      if Task.isCancelled {
        return
      }
      await refreshOutcome()
    }
  }

  func captureAnother() async {
    navigation.startOver(with: .scan(.newReceipt))
  }

  func backToReceipts() {
    navigation.backToReceipts()
  }
}
