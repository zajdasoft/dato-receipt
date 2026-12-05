import Foundation
import Observation

/// Screen 4 · Popiš svůj nákup: one required description, then save.
@MainActor
@Observable
final class DescribeViewModel {
  var text: String
  private(set) var isSaving = false
  private(set) var saveFailed = false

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

  func save() async {
    guard canSave else {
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

  func back() {
    navigation.goBack()
  }
}
