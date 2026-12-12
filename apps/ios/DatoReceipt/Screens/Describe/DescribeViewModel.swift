import Foundation
import Observation

/// Screen 4 · Popiš svůj nákup: one required description, then save.
@MainActor
@Observable
final class DescribeViewModel {
  var text: String
  private(set) var isSaving = false
  private(set) var saveFailed = false
  /// Whether the system folder picker is up (the first save asks for the remote folder).
  var isChoosingFolder = false
  private(set) var folderFailed = false

  private let request: DescribeRequest
  private let library: ReceiptLibrary
  private let navigation: any AppNavigation

  init(request: DescribeRequest, library: ReceiptLibrary, navigation: any AppNavigation) {
    self.request = request
    self.library = library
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

  /// Whether saving will first ask for the remote folder.
  var needsFolder: Bool {
    library.needsFolder
  }

  func save() async {
    guard canSave else {
      return
    }
    guard !library.needsFolder else {
      folderFailed = false
      isChoosingFolder = true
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

  /// The picker's answer (`nil` when the choice could not be opened); a usable folder continues the save.
  func folderChosen(_ folder: URL?) async {
    do {
      guard let folder else {
        throw FolderChoiceError.unreadable
      }
      try library.chooseFolder(folder)
    } catch {
      folderFailed = true
      return
    }
    await save()
  }

  func back() {
    navigation.goBack()
  }
}
