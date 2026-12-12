import Foundation

/// Where a receipt's PDF goes and what it is called.
protocol FileNaming: Sendable {
  /// The folder for a receipt captured at `date`, `template` expanded for its
  /// month, e.g. `["Účtenky", "2026", "12"]`.
  func folder(for date: Date, template: FolderTemplate) -> [String]

  /// A file name, unique among `takenNames` (compared without regard to case).
  func fileName(purchaseDescription: String, createdAt: Date, takenNames: Set<String>) -> String
}
