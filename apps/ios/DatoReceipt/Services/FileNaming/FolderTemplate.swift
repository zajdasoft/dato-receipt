import Foundation

/// Where a storage files receipts, as the user writes it: folders separated
/// by `/`, with `{YYYY}` (year), `{MM}` (month with a leading zero) and `{M}`
/// (month without), in any letter case. Everything else is kept as typed,
/// diacritics included; tokens are optional, so a single flat folder is fine.
/// What OneDrive refuses in a folder name is refused here too.
struct FolderTemplate: Hashable, Sendable {
  static let standard = FolderTemplate(checked: "Účtenky/{YYYY}/{MM}")
  /// Characters OneDrive does not accept in a folder name.
  static let refusedCharacters: [Character] = [":", "*", "?", "\"", "<", ">", "|", "\\"]

  let text: String

  private init(checked text: String) {
    self.text = text
  }

  /// The template, or why `text` cannot be one. Spaces around it are dropped.
  static func parse(_ text: String) -> Result<FolderTemplate, FolderTemplateProblem> {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      return .failure(.empty)
    }
    guard !trimmed.hasPrefix("/") else {
      return .failure(.leadingSlash)
    }
    let segments = trimmed.split(separator: "/", omittingEmptySubsequences: false)
    if segments.contains(where: { $0 == ".." }) {
      return .failure(.parentFolder)
    }
    if segments.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
      return .failure(.emptySegment)
    }
    if let refused = trimmed.first(where: { refusedCharacters.contains($0) }) {
      return .failure(.refusedCharacter(String(refused)))
    }
    if segments.contains(where: { $0.hasSuffix(" ") || $0.hasSuffix(".") }) {
      return .failure(.folderEnding)
    }
    return .success(FolderTemplate(checked: trimmed))
  }

  /// The folders for a receipt of `month` (1–12) in `year`.
  func folders(year: Int, month: Int) -> [String] {
    let paddedMonth = month < 10 ? "0\(month)" : String(month)
    return text.split(separator: "/").map { segment in
      segment
        .replacingOccurrences(of: "{YYYY}", with: String(year), options: .caseInsensitive)
        .replacingOccurrences(of: "{MM}", with: paddedMonth, options: .caseInsensitive)
        .replacingOccurrences(of: "{M}", with: String(month), options: .caseInsensitive)
    }
  }
}

/// Why a folder template was refused.
enum FolderTemplateProblem: Error, Hashable, Sendable {
  case empty
  /// A `..` segment would leave the storage's folder.
  case parentFolder
  case leadingSlash
  /// `//`, a trailing `/` or a segment of spaces.
  case emptySegment
  /// One of `FolderTemplate.refusedCharacters`, the first one typed.
  case refusedCharacter(String)
  /// A folder name ending in a space or a period.
  case folderEnding
}
