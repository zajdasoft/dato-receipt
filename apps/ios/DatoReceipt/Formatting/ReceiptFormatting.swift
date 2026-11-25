import Foundation

/// Formats receipt values the way a Czech receipt prints them, whatever the
/// phone's region: the data is Czech, so are its amounts and dates.
enum ReceiptFormatting {
  static let locale = Locale(identifier: "cs_CZ")
  static let timeZone = TimeZone(identifier: "Europe/Prague") ?? .current

  static var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    calendar.locale = locale
    return calendar
  }

  /// `3 790,00`
  static func amount(_ money: Money) -> String {
    money.amount.formatted(.number.precision(.fractionLength(2)).locale(locale))
  }

  /// `7 104,00 Kč`
  static func currency(_ money: Money) -> String {
    money.amount.formatted(.currency(code: "CZK").precision(.fractionLength(2)).locale(locale))
  }

  /// `14. 10. · 18:21`
  static func dayMonthAndTime(_ date: Date) -> String {
    let components = calendar.dateComponents([.day, .month, .hour, .minute], from: date)
    return "\(number(components.day)). \(number(components.month)). · \(twoDigits(components.hour)):\(twoDigits(components.minute))"
  }

  /// `14. 10. 2026 18:21`
  static func dateAndTime(_ date: Date) -> String {
    let components = calendar.dateComponents([.hour, .minute], from: date)
    return "\(self.date(date)) \(twoDigits(components.hour)):\(twoDigits(components.minute))"
  }

  /// `14. 10. 2026`
  static func date(_ date: Date) -> String {
    let components = calendar.dateComponents([.day, .month, .year], from: date)
    return "\(number(components.day)). \(number(components.month)). \(number(components.year))"
  }

  /// `1,83` for 1829 mm
  static func meters(millimeters: Int) -> String {
    let meters = Decimal(millimeters) / Decimal(1000)
    return meters.formatted(.number.precision(.fractionLength(2)).locale(locale))
  }

  private static func number(_ value: Int?) -> String {
    String(value ?? 0)
  }

  private static func twoDigits(_ value: Int?) -> String {
    let text = String(value ?? 0)
    return text.count < 2 ? "0" + text : text
  }
}
