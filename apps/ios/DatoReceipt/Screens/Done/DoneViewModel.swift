import Foundation
import Observation

/// Screen 5 · Uloženo. "Papír můžeš vyhodit" only once a provider that can
/// confirm a copy off the phone confirms the receipt stored; otherwise the
/// user keeps the paper (R1; `ReceiptLibrary` applies the capability). The
/// screen keeps asking while it shows, so the message turns when the upload lands.
@MainActor
@Observable
final class DoneViewModel {
  private(set) var outcome: UploadOutcome

  private let saved: SavedReceipt
  private let library: ReceiptLibrary
  private let navigation: any AppNavigation

  init(
    saved: SavedReceipt,
    library: ReceiptLibrary,
    navigation: any AppNavigation
  ) {
    self.saved = saved
    self.library = library
    self.navigation = navigation
    outcome = saved.outcome
  }

  /// "Naskenovat další".
  var captureAnotherTitle: LocalizedStringResource {
    LocalizedStringResource("done.scanAnother")
  }

  /// Whether the paper may go in the bin: only when confirmed stored remotely too.
  var paperCanBeThrownAway: Bool {
    outcome == .stored
  }

  var title: LocalizedStringResource {
    switch outcome {
    case .stored:
      LocalizedStringResource("done.stored.title")
    case .pending:
      LocalizedStringResource("done.waiting.title")
    case .unconfirmed:
      LocalizedStringResource("done.unconfirmed.title")
    }
  }

  var message: LocalizedStringResource {
    switch outcome {
    case .stored:
      LocalizedStringResource("done.stored.message")
    case .pending:
      LocalizedStringResource("done.waiting.message")
    case .unconfirmed:
      LocalizedStringResource("done.unconfirmed.message")
    }
  }

  var purchaseDescription: String {
    saved.receipt.purchaseDescription
  }

  /// "OneDrive › Účtenky › 2026 › 12".
  var location: LocalizedStringResource {
    let storageName = library.provider(of: saved.receipt).map { String(localized: $0.name) }
    return saved.receipt.remoteFile.folderLabel(storageName: storageName)
  }

  /// Asks the storage once and takes over its answer.
  func refreshOutcome() async {
    if let receipt = await library.refreshUpload(of: saved.receipt.id) {
      outcome = UploadOutcome(receipt.uploadState)
    }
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
