import Foundation

/// Reads the compiled String Catalog of the app bundle per language.
enum LocalizationCatalog {
  /// The text the compiled String Catalog holds for `key` in `language`, or `nil` when it has none.
  static func text(forKey key: String, language: String) -> String? {
    guard let bundle = bundle(for: language) else {
      return nil
    }
    let missing = "\u{FFFF}missing"
    let value = bundle.localizedString(forKey: key, value: missing, table: "Localizable")
    return value == missing ? nil : value
  }

  /// Every compiled entry of `language` in `table`: plain strings and plural rules, keyed by catalog key.
  static func entries(language: String, table: String = "Localizable") -> [String: Any] {
    guard let bundle = bundle(for: language) else {
      return [:]
    }
    var entries: [String: Any] = [:]
    for fileExtension in ["strings", "stringsdict"] {
      guard
        let url = bundle.url(forResource: table, withExtension: fileExtension),
        let dictionary = NSDictionary(contentsOf: url) as? [String: Any]
      else {
        continue
      }
      entries.merge(dictionary) { current, _ in current }
    }
    return entries
  }

  private static func bundle(for language: String) -> Bundle? {
    guard let path = Bundle.main.path(forResource: language, ofType: "lproj") else {
      return nil
    }
    return Bundle(path: path)
  }
}
