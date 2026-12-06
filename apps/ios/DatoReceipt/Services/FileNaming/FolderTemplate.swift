import Foundation

/// Where a storage files receipts, as the user writes it: folders separated
/// by `/`, with `{YYYY}` (year), `{MM}` (month with a leading zero) and `{M}`
/// (month without). Everything else is kept as typed, diacritics included;
/// tokens are optional, so a single flat folder is fine.
struct FolderTemplate: Hashable, Sendable {
  static let standard = FolderTemplate(checked: "Účtenky/{YYYY}/{MM}")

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
    return .success(FolderTemplate(checked: trimmed))
  }

  /// The folders for a receipt of `month` (1–12) in `year`.
  func folders(year: Int, month: Int) -> [String] {
    let paddedMonth = month < 10 ? "0\(month)" : String(month)
    return text.split(separator: "/").map { segment in
      segment
        .replacingOccurrences(of: "{YYYY}", with: String(year))
        .replacingOccurrences(of: "{MM}", with: paddedMonth)
        .replacingOccurrences(of: "{M}", with: String(month))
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
}
