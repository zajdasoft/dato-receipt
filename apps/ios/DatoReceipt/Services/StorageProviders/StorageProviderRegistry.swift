import Foundation
import Observation

/// The storage providers this build offers, the one the user chose and each
/// provider's folder template. Both are remembered in `defaults` (none: kept
/// for this launch only).
@MainActor
@Observable
final class StorageProviderRegistry {
  static let activeKey = "storageProvider"

  let providers: [any StorageProvider]
  private(set) var activeId: StorageProviderID?
  private var folderTemplates: [StorageProviderID: FolderTemplate] = [:]
  @ObservationIgnored private let defaults: UserDefaults?

  /// `initial` is the choice when `defaults` remembers none.
  init(providers: [any StorageProvider], defaults: UserDefaults?, initial: StorageProviderID? = nil) {
    self.providers = providers
    self.defaults = defaults
    let remembered = defaults?.string(forKey: Self.activeKey).map(StorageProviderID.init(rawValue:))
    let candidate = remembered ?? initial
    activeId = providers.contains { $0.id == candidate } ? candidate : nil
    for provider in providers {
      if let text = defaults?.string(forKey: Self.folderTemplateKey(for: provider.id)),
        case .success(let template) = FolderTemplate.parse(text)
      {
        folderTemplates[provider.id] = template
      }
    }
  }

  static func folderTemplateKey(for id: StorageProviderID) -> String {
    "storageProvider.\(id.rawValue).folderTemplate"
  }

  /// Where the provider files receipts; the standard template until the user sets one.
  func folderTemplate(for id: StorageProviderID) -> FolderTemplate {
    folderTemplates[id] ?? .standard
  }

  func setFolderTemplate(_ template: FolderTemplate, for id: StorageProviderID) {
    folderTemplates[id] = template
    defaults?.set(template.text, forKey: Self.folderTemplateKey(for: id))
  }

  /// The chosen provider; `nil` until the user chooses one.
  var active: (any StorageProvider)? {
    provider(id: activeId)
  }

  /// The provider with `id`, if this build has it.
  func provider(id: StorageProviderID?) -> (any StorageProvider)? {
    guard let id else {
      return nil
    }
    return providers.first { $0.id == id }
  }

  /// Makes the provider with `id` the one new receipts go to; an unknown id changes nothing.
  func choose(_ id: StorageProviderID) {
    guard provider(id: id) != nil else {
      return
    }
    activeId = id
    defaults?.set(id.rawValue, forKey: Self.activeKey)
  }
}
