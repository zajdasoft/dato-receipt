import Foundation
import Observation

/// Screen 4 · Popiš svůj nákup: one required description, then save.
@MainActor
@Observable
final class DescribeViewModel {
  var text: String
  private(set) var isSaving = false
  private(set) var saveFailed = false
  /// Whether the storage choice is up: the first save asks where receipts go,
  /// and so does a save while the chosen provider is signed out.
  var isChoosingStorage = false
  let storageChoice: StorageChoiceViewModel

  private let request: DescribeRequest
  private let library: ReceiptLibrary
  private let navigation: any AppNavigation

  init(request: DescribeRequest, library: ReceiptLibrary, storageChoice: StorageChoiceViewModel, navigation: any AppNavigation) {
    self.request = request
    self.library = library
    self.storageChoice = storageChoice
    self.navigation = navigation
    switch request {
    case .newReceipt:
      text = ""
    case .replacement(let id, _), .correction(let id):
      text = library.receipt(id: id)?.purchaseDescription ?? ""
    }
  }

  /// Whether the text holds nothing but whitespace.
  var needsDescription: Bool {
    text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  /// Saving, or signing in on the way to the first save: the screen shows it is working.
  var isBusy: Bool {
    isSaving || storageChoice.isWorking
  }

  /// Uložit stays disabled until the text holds more than whitespace.
  var canSave: Bool {
    !isSaving && !needsDescription
  }

  var backTitle: LocalizedStringResource {
    switch request {
    case .newReceipt, .replacement:
      LocalizedStringResource("describe.backToScan")
    case .correction:
      LocalizedStringResource("describe.back")
    }
  }

  /// Whether saving will first ask where receipts go.
  var needsStorage: Bool {
    library.needsStorage
  }

  func save() async {
    guard canSave else {
      return
    }
    guard !library.needsStorage else {
      isChoosingStorage = true
      return
    }
    isSaving = true
    saveFailed = false
    defer { isSaving = false }
    do {
      switch request {
      case .newReceipt(let page):
        let saved = try await library.addReceipt(page: page, purchaseDescription: text)
        navigation.startOver(with: .done(saved))
      case .replacement(let id, let page):
        let saved = try await library.replaceScan(of: id, with: page, purchaseDescription: text)
        navigation.startOver(with: .done(saved))
      case .correction(let id):
        _ = try await library.updateDescription(of: id, to: text)
        navigation.goBack()
      }
    } catch {
      saveFailed = true
    }
  }

  /// The provider picked in the storage choice; once it is ready (signed in), the save goes on.
  func chooseStorage(_ id: StorageProviderID) async {
    await storageChoice.choose(id)
    guard !library.needsStorage else {
      return
    }
    isChoosingStorage = false
    await save()
  }

  func back() {
    navigation.goBack()
  }
}
