import Foundation
import Observation

/// Screen 5 · Uloženo. "Papír můžeš vyhodit" only once the remote store
/// reports the receipt stored; otherwise the user keeps the paper (R1).
@MainActor
@Observable
final class DoneViewModel {
  private let saved: SavedReceipt
  private let navigation: any AppNavigation

  init(saved: SavedReceipt, navigation: any AppNavigation) {
    self.saved = saved
    self.navigation = navigation
  }

  /// Whether the paper may go in the bin: only when stored remotely too.
  var paperCanBeThrownAway: Bool {
    saved.outcome == .stored
  }

  var title: LocalizedStringResource {
    paperCanBeThrownAway
      ? LocalizedStringResource("done.stored.title")
      : LocalizedStringResource("done.waiting.title")
  }

  var message: LocalizedStringResource {
    paperCanBeThrownAway
      ? LocalizedStringResource("done.stored.message")
      : LocalizedStringResource("done.waiting.message")
  }

  var purchaseDescription: String {
    saved.receipt.purchaseDescription
  }

  var location: LocalizedStringResource {
    saved.receipt.remoteFile.folderLabel
  }

  func scanAnother() {
    navigation.startOver(with: .scan(.newReceipt))
  }

  func backToReceipts() {
    navigation.backToReceipts()
  }
}
