import Foundation

/// Named so, since `Task` is taken by Swift concurrency.
nonisolated struct TaskItem: Codable, Identifiable, Hashable, Sendable {
    /// Made on the device, so a task exists before the back end knows it
    let id: UUID
    var name: String
    var description = ""
    var dueDate: Date?
    var closed = false
    var closingDate: Date? = nil
    var list = TaskListType.inbox
    /// The place in the list, see OrderKeys
    var orderKey: String? = nil
    /// The number the back end gave the task, it breaks the ties of the keys like on the back end
    var serverId: Int? = nil

    /// The order of the back end: by the key, the tasks without it first, then by the number
    static func inOrder(_ a: TaskItem, _ b: TaskItem) -> Bool {
        if a.orderKey != b.orderKey {
            guard let keyA = a.orderKey else { return true }
            guard let keyB = b.orderKey else { return false }
            return OrderKeys.less(keyA, keyB)
        }
        if a.serverId != b.serverId { return (a.serverId ?? .max) < (b.serverId ?? .max) }
        return a.id.uuidString < b.id.uuidString
    }
}

/// The closed tasks by the day they were closed, newest first as the back end returns them.
/// Tasks closed before the back end recorded the date go last.
nonisolated enum ClosingDays {
    struct Day: Identifiable, Equatable {
        /// The start of the day, nil for the tasks without a closing date
        let start: Date?
        var tasks: [TaskItem]
        var id: Date { start ?? .distantPast }
    }

    static func group(_ tasks: [TaskItem], calendar: Calendar = DueDates.calendar()) -> [Day] {
        var days: [Day] = []
        var undated: [TaskItem] = []
        for task in tasks {
            guard let date = task.closingDate else { undated.append(task); continue }
            let start = calendar.startOfDay(for: date)
            if let index = days.firstIndex(where: { $0.start == start }) {
                days[index].tasks.append(task)
            } else {
                days.append(Day(start: start, tasks: [task]))
            }
        }
        return undated.isEmpty ? days : days + [Day(start: nil, tasks: undated)]
    }

    /// "Today", "Yesterday", then the weekday and the date like in Reminders, nil for the undated tasks
    static func title(of start: Date, now: Date = .now, locale: Locale = .current, calendar: Calendar = DueDates.calendar()) -> String {
        if (-1...0).contains(DueDates.days(from: now, to: start, calendar: calendar)) {
            return DueDates.label(of: start, now: now, locale: locale, calendar: calendar)
        }
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).day().month(.wide)
        if !calendar.isDate(start, equalTo: now, toGranularity: .year) { style = style.year() }
        let title = start.formatted(style)
        return title.prefix(1).uppercased(with: locale) + title.dropFirst()
    }
}

nonisolated enum TaskListType: String, Codable, Sendable, CaseIterable {
    case inbox = "INBOX"
    /// The open tasks that are not needed any time soon, they stay out of sight until the user looks for them
    case later = "LATER"
    case closed = "CLOSED"
}

nonisolated struct User: Decodable, Sendable {
    let accountId: String
    let name: String
    let temporary: Bool
}
