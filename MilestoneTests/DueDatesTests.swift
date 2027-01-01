import Foundation
import Testing
@testable import Milestone

struct DueDatesTests {
    private let calendar = DueDates.calendar(TimeZone(identifier: "Europe/Berlin")!)

    private func date(_ value: String) -> Date {
        var components = DateComponents()
        let parts = value.split(separator: "-").map { Int($0)! }
        (components.year, components.month, components.day, components.hour) = (parts[0], parts[1], parts[2], 12)
        return calendar.date(from: components)!
    }

    @Test func aDueDateIsTheEndOfTheLocalDay() {
        let end = DueDates.endOfDay(date("2026-03-10"), calendar: calendar)
        #expect(JSON.format(end) == "2026-03-10T22:59:59.999Z")
    }

    @Test(arguments: [
        ("2026-03-09", "Yesterday", "Вчера"),
        ("2026-03-10", "Today", "Сегодня"),
        ("2026-03-11", "Tomorrow", "Завтра"),
        ("2026-03-12", "Thursday", "Четверг"),
        ("2026-03-16", "Monday", "Понедельник"),
        ("2026-03-17", "17.03.2026", "17.03.2026"),
        ("2026-03-05", "05.03.2026", "05.03.2026"),
    ])
    func theLabelIsRelativeForTheNearestDays(day: String, english: String, russian: String) {
        let now = date("2026-03-10")
        let due = DueDates.endOfDay(date(day), calendar: calendar)
        #expect(DueDates.label(of: due, now: now, locale: Locale(identifier: "en"), calendar: calendar) == english)
        #expect(DueDates.label(of: due, now: now, locale: Locale(identifier: "ru"), calendar: calendar) == russian)
    }

    @Test func theToneTellsOverdueAndTodayTasks() {
        let now = date("2026-03-10")
        #expect(DueDates.tone(of: DueDates.endOfDay(date("2026-03-09"), calendar: calendar), now: now, calendar: calendar) == .overdue)
        #expect(DueDates.tone(of: DueDates.endOfDay(now, calendar: calendar), now: now, calendar: calendar) == .today)
        #expect(DueDates.tone(of: DueDates.endOfDay(date("2026-03-11"), calendar: calendar), now: now, calendar: calendar) == .normal)
    }

    @Test(arguments: ["2026-03-09", "2026-03-11", "2026-03-15"])
    func nextWeekIsTheNextMonday(day: String) {
        #expect(DueDates.nextWeek(now: date(day), calendar: calendar) == DueDates.endOfDay(date("2026-03-16"), calendar: calendar))
    }
}

struct JSONTests {
    @Test func microsecondsFromTheBackEndAreParsed() throws {
        let task = try JSON.decoder.decode(SyncChanges.SyncedTask.self, from: Data(#"{"id":1,"uuid":"1C4B0B8E-4D21-4C57-9B0E-2F8D4B1E6A11","name":"a","description":"","dueDate":"2027-01-02T02:15:59.644877Z","closed":false,"closingDate":null,"listId":1,"orderKey":"a0","deleted":false}"#.utf8))
        #expect(task.dueDate?.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)) == "2027-01-02T02:15:59.644Z")
    }

    @Test func onlyTheSetChangesAreSentAndARemovedDateIsNull() throws {
        let change = TaskChange(dueDate: .remove)
        let json = String(decoding: try JSON.encoder.encode(change), as: UTF8.self)
        #expect(json == #"{"dueDate":null}"#)
        #expect(try JSON.decoder.decode(TaskChange.self, from: Data(json.utf8)) == change)
        #expect(try JSON.decoder.decode(TaskChange.self, from: Data(#"{"name":"a"}"#.utf8)).dueDate == nil)
    }
}
