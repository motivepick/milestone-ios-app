import Foundation

/// The due date rules of the web app: a task is due at the end of a local day, the label is relative for the nearest days.
nonisolated enum DueDates {
    enum Tone: Equatable {
        case overdue, today, normal
    }

    /// Like the web app, weeks start on Monday regardless of the locale.
    static func calendar(_ timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        return calendar
    }

    static func endOfDay(_ date: Date, calendar: Calendar = calendar()) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: DateComponents(day: 1, second: -1), to: start)!.addingTimeInterval(0.999)
    }

    static func today(now: Date = .now, calendar: Calendar = calendar()) -> Date { endOfDay(now, calendar: calendar) }

    static func tomorrow(now: Date = .now, calendar: Calendar = calendar()) -> Date {
        endOfDay(calendar.date(byAdding: .day, value: 1, to: now)!, calendar: calendar)
    }

    /// Monday of the next week.
    static func nextWeek(now: Date = .now, calendar: Calendar = calendar()) -> Date {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)!.start
        return endOfDay(calendar.date(byAdding: .weekOfYear, value: 1, to: weekStart)!, calendar: calendar)
    }

    static func days(from now: Date, to date: Date, calendar: Calendar = calendar()) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day!
    }

    static func tone(of date: Date, now: Date = .now, calendar: Calendar = calendar()) -> Tone {
        switch days(from: now, to: date, calendar: calendar) {
        case ..<0: .overdue
        case 0: .today
        default: .normal
        }
    }

    /// "yesterday", "today" and "tomorrow", the weekday within a week, otherwise the date.
    static func label(of date: Date, now: Date = .now, locale: Locale = .current, calendar: Calendar = calendar()) -> String {
        let diff = days(from: now, to: date, calendar: calendar)
        if (-1...1).contains(diff) {
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.dateTimeStyle = .named
            return formatter.localizedString(from: DateComponents(day: diff)).capitalized(with: locale)
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = (2...6).contains(diff) ? "cccc" : "dd.MM.yyyy"
        return formatter.string(from: date).capitalized(with: locale)
    }
}
