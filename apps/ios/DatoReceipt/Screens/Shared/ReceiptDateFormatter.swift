import Foundation

/// How a receipt's date reads in the history: today, yesterday, or a day.
enum ReceiptDay: Equatable {
  case today
  case yesterday
  /// `12. 12.` this year, `12. 12. 2025` another year.
  case date(String)
}

/// Formats receipt dates the Czech way whatever the phone's region ("Dnes 18:21",
/// "12. 12. 17:02"); only the words "today" and "yesterday" follow the language.
struct ReceiptDateFormatter {
  private let calendar: Calendar
  private let now: () -> Date

  init(timeZone: TimeZone = .current, now: @escaping () -> Date = Date.init) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    self.calendar = calendar
    self.now = now
  }

  /// "Dnes 18:21" / "Today 18:21", "Včera 07:45", "12. 12. 17:02".
  func text(for date: Date) -> String {
    let time = time(of: date)
    switch day(of: date) {
    case .today:
      return String(localized: "date.today \(time)")
    case .yesterday:
      return String(localized: "date.yesterday \(time)")
    case .date(let day):
      return "\(day) \(time)"
    }
  }

  func day(of date: Date) -> ReceiptDay {
    let today = calendar.startOfDay(for: now())
    let day = calendar.startOfDay(for: date)
    if day == today {
      return .today
    }
    if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), day == yesterday {
      return .yesterday
    }
    let components = calendar.dateComponents([.day, .month, .year], from: date)
    let dayAndMonth = "\(components.day ?? 0). \(components.month ?? 0)."
    if components.year == calendar.component(.year, from: today) {
      return .date(dayAndMonth)
    }
    return .date("\(dayAndMonth) \(components.year ?? 0)")
  }

  /// `07:45`
  func time(of date: Date) -> String {
    let components = calendar.dateComponents([.hour, .minute], from: date)
    return Self.twoDigits(components.hour) + ":" + Self.twoDigits(components.minute)
  }

  private static func twoDigits(_ value: Int?) -> String {
    let text = String(value ?? 0)
    return text.count < 2 ? "0" + text : text
  }
}
