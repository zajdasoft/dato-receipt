import Foundation
import Observation

/// The storage providers this build offers and the one the user chose. The
/// choice is remembered in `defaults` (none: kept for this launch only).
@MainActor
@Observable
final class StorageProviderRegistry {
  static let activeKey = "storageProvider"

  let providers: [any StorageProvider]
  private(set) var activeId: StorageProviderID?
  @ObservationIgnored private let defaults: UserDefaults?

  /// `initial` is the choice when `defaults` remembers none.
  init(providers: [any StorageProvider], defaults: UserDefaults?, initial: StorageProviderID? = nil) {
    self.providers = providers
    self.defaults = defaults
    let remembered = defaults?.string(forKey: Self.activeKey).map(StorageProviderID.init(rawValue:))
    let candidate = remembered ?? initial
    activeId = providers.contains { $0.id == candidate } ? candidate : nil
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
