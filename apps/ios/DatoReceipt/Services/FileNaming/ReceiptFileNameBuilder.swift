import Foundation

/// Names a receipt's PDF `YYYY-MM-DD_HH-MM_<description>.pdf` and files it in
/// the storage's `FolderTemplate` (`Účtenky/<year>/<month>` unless the user
/// set another). The description keeps only ASCII letters and digits
/// (diacritics removed, other scripts transliterated), joined by underscores,
/// so the name is safe on any file system; it is cut at a word boundary to
/// `maximumDescriptionLength` and numbered `_2`, `_3`, … when the name is taken.
struct ReceiptFileNameBuilder: FileNaming {
  static let fileExtension = "pdf"
  static let maximumDescriptionLength = 80
  /// Used when nothing of the description survives, e.g. "!!!".
  static let fallbackDescription = "uctenka"

  private let calendar: Calendar

  /// Dates and times are taken in `timeZone`: the phone's own by default.
  init(timeZone: TimeZone = .current) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    self.calendar = calendar
  }

  func folder(for date: Date, template: FolderTemplate) -> [String] {
    let components = calendar.dateComponents([.year, .month], from: date)
    return template.folders(year: components.year ?? 0, month: components.month ?? 0)
  }

  func fileName(purchaseDescription: String, createdAt: Date, takenNames: Set<String>) -> String {
    let stem = datePrefix(createdAt) + "_" + Self.safeDescription(purchaseDescription)
    let taken = Set(takenNames.map { $0.lowercased() })
    var candidate = "\(stem).\(Self.fileExtension)"
    var number = 2
    while taken.contains(candidate.lowercased()) {
      candidate = "\(stem)_\(number).\(Self.fileExtension)"
      number += 1
    }
    return candidate
  }

  /// `2026-12-05_18-21`
  private func datePrefix(_ date: Date) -> String {
    let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    let day = [String(components.year ?? 0), Self.twoDigits(components.month), Self.twoDigits(components.day)]
    let time = [Self.twoDigits(components.hour), Self.twoDigits(components.minute)]
    return day.joined(separator: "-") + "_" + time.joined(separator: "-")
  }

  private static func safeDescription(_ text: String) -> String {
    let words = asciiWords(in: transliterated(text))
    var result = ""
    for word in words {
      let longer = result.isEmpty ? word : result + "_" + word
      if longer.count > maximumDescriptionLength {
        if result.isEmpty {
          result = String(word.prefix(maximumDescriptionLength))
        }
        break
      }
      result = longer
    }
    return result.isEmpty ? fallbackDescription : result
  }

  private static func transliterated(_ text: String) -> String {
    text.applyingTransform(StringTransform("Any-Latin; Latin-ASCII"), reverse: false)
      ?? text.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
  }

  /// Runs of ASCII letters and digits; everything else separates words.
  private static func asciiWords(in text: String) -> [String] {
    var words: [String] = []
    var current = ""
    for scalar in text.unicodeScalars {
      if scalar.isASCII && CharacterSet.alphanumerics.contains(scalar) {
        current.unicodeScalars.append(scalar)
      } else if !current.isEmpty {
        words.append(current)
        current = ""
      }
    }
    if !current.isEmpty {
      words.append(current)
    }
    return words
  }

  private static func twoDigits(_ value: Int?) -> String {
    let text = String(value ?? 0)
    return text.count < 2 ? "0" + text : text
  }
}
