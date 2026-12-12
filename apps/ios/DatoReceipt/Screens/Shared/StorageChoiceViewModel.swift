import Foundation
import Observation

/// One storage provider as the user sees it in the choice.
struct StorageOption: Identifiable {
  /// What the row's button does.
  enum Action: Equatable {
    /// Vybrat: make it the provider new receipts go to (signing in when it needs that).
    case choose
    /// Přihlásit: the chosen provider needs a sign-in.
    case signIn
    /// Odhlásit: the chosen provider is signed in.
    case signOut
    /// The chosen provider, nothing to do.
    case inUse
  }

  let id: StorageProviderID
  let name: LocalizedStringResource
  let symbolName: String
  let summary: LocalizedStringResource
  let isActive: Bool
  let action: Action
}

/// Where receipts are stored: the providers on offer, the one chosen, signing
/// in and out. Nastavení → Úložiště and the first-save question share it; it
/// knows providers only through `StorageProvider`.
@MainActor
@Observable
final class StorageChoiceViewModel {
  private(set) var signInProblem = false
  private(set) var isWorking = false

  private let storage: StorageProviderRegistry
  private let fileNaming: any FileNaming

  init(storage: StorageProviderRegistry, fileNaming: any FileNaming) {
    self.storage = storage
    self.fileNaming = fileNaming
  }

  var options: [StorageOption] {
    storage.providers.map { provider in
      let isActive = provider.id == storage.activeId
      return StorageOption(
        id: provider.id,
        name: provider.name,
        symbolName: provider.symbolName,
        summary: provider.summary,
        isActive: isActive,
        action: Self.action(for: provider, isActive: isActive)
      )
    }
  }

  /// "OneDrive › Účtenky › rok › měsíc": where new receipts go; `nil` until a provider is chosen.
  var activeLocation: LocalizedStringResource? {
    guard let active = storage.active else {
      return nil
    }
    let root = fileNaming.folder(for: Date()).first ?? ""
    let path = [String(localized: active.name), root].joined(separator: " › ")
    return LocalizedStringResource("settings.storage.location \(path)")
  }

  /// Chooses the provider and, when it needs one, asks for a sign-in.
  func choose(_ id: StorageProviderID) async {
    signInProblem = false
    storage.choose(id)
    guard let provider = storage.provider(id: id), provider.capabilities.contains(.needsSignIn), !provider.isReady else {
      return
    }
    await signIn(id)
  }

  /// Opens the provider's sign-in; a sign-in the user closes is no problem to report.
  func signIn(_ id: StorageProviderID) async {
    guard let provider = storage.provider(id: id) else {
      return
    }
    signInProblem = false
    isWorking = true
    defer { isWorking = false }
    do {
      try await provider.signIn()
    } catch StorageSignInError.cancelled {
      return
    } catch {
      signInProblem = true
    }
  }

  func signOut(_ id: StorageProviderID) async {
    await storage.provider(id: id)?.signOut()
  }

  private static func action(for provider: any StorageProvider, isActive: Bool) -> StorageOption.Action {
    guard isActive else {
      return .choose
    }
    guard provider.capabilities.contains(.needsSignIn) else {
      return .inUse
    }
    return provider.isReady ? .signOut : .signIn
  }
}
