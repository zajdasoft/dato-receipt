import Foundation
import Observation

/// One storage provider as the user sees it in the choice: one of them is ticked.
struct StorageOption: Identifiable {
  let id: StorageProviderID
  let name: LocalizedStringResource
  let symbolName: String
  let summary: LocalizedStringResource
  let isActive: Bool
}

/// The sign-in row of a provider with accounts, apart from the choice.
struct StorageAccount: Identifiable {
  let id: StorageProviderID
  let name: LocalizedStringResource
  /// Přihlásit when `false`, Odhlásit when `true`.
  let isSignedIn: Bool
}

/// Where receipts are stored: the providers on offer as a single choice, the
/// sign-in rows, and the folder template of the chosen one. Nastavení →
/// Úložiště and the first-save question share it; it knows providers only
/// through `StorageProvider`.
@MainActor
@Observable
final class StorageChoiceViewModel {
  private(set) var signInProblem = false
  private(set) var isWorking = false
  /// The template field of the chosen provider; saved with `saveTemplate()`.
  var templateDraft: String
  /// Why the template typed last was not saved.
  private(set) var templateProblem: FolderTemplateProblem?

  private let storage: StorageProviderRegistry
  private let fileNaming: any FileNaming
  private let now: () -> Date

  init(storage: StorageProviderRegistry, fileNaming: any FileNaming, now: @escaping () -> Date = Date.init) {
    self.storage = storage
    self.fileNaming = fileNaming
    self.now = now
    templateDraft = storage.activeId.map { storage.folderTemplate(for: $0).text } ?? FolderTemplate.standard.text
  }

  var options: [StorageOption] {
    storage.providers.map { provider in
      StorageOption(
        id: provider.id,
        name: provider.name,
        symbolName: provider.symbolName,
        summary: provider.summary,
        isActive: provider.id == storage.activeId
      )
    }
  }

  /// Every provider that needs a sign-in, whether chosen or not.
  var accounts: [StorageAccount] {
    storage.providers
      .filter { $0.capabilities.contains(.needsSignIn) }
      .map { StorageAccount(id: $0.id, name: $0.name, isSignedIn: $0.isReady) }
  }

  /// Whether a provider is chosen, so its folder can be set.
  var hasActiveStorage: Bool {
    storage.active != nil
  }

  /// "OneDrive › Accounting › 2026 › invoices › 12 › accepted": where a receipt
  /// saved now goes; `nil` until a provider is chosen.
  var activePath: String? {
    guard let active = storage.active else {
      return nil
    }
    let folders = fileNaming.folder(for: now(), template: storage.folderTemplate(for: active.id))
    return ([String(localized: active.name)] + folders).joined(separator: " › ")
  }

  /// "Účtenky teď jdou do OneDrive › …"; `nil` until a provider is chosen.
  var activeLocation: LocalizedStringResource? {
    activePath.map { LocalizedStringResource("settings.storage.location \($0)") }
  }

  /// Saves the template field for the chosen provider, or says why it cannot.
  func saveTemplate() {
    guard let id = storage.activeId else {
      return
    }
    switch FolderTemplate.parse(templateDraft) {
    case .success(let template):
      storage.setFolderTemplate(template, for: id)
      templateDraft = template.text
      templateProblem = nil
    case .failure(let problem):
      templateProblem = problem
    }
  }

  /// Chooses the provider and, when it needs one, asks for a sign-in.
  func choose(_ id: StorageProviderID) async {
    signInProblem = false
    storage.choose(id)
    templateDraft = storage.folderTemplate(for: id).text
    templateProblem = nil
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
}

extension FolderTemplateProblem {
  /// What to change, for the line under the template field.
  var message: LocalizedStringResource {
    switch self {
    case .empty:
      LocalizedStringResource("settings.storage.template.problem.empty")
    case .parentFolder:
      LocalizedStringResource("settings.storage.template.problem.parentFolder")
    case .leadingSlash:
      LocalizedStringResource("settings.storage.template.problem.leadingSlash")
    case .emptySegment:
      LocalizedStringResource("settings.storage.template.problem.emptySegment")
    case .refusedCharacter(let character):
      LocalizedStringResource("settings.storage.template.problem.character \(character)")
    case .folderEnding:
      LocalizedStringResource("settings.storage.template.problem.folderEnding")
    }
  }
}
