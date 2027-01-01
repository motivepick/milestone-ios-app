import Foundation
import Testing
@testable import Milestone

struct ClosingDaysTests {
    private let calendar = DueDates.calendar(TimeZone(identifier: "Europe/Berlin")!)
    private let now = JSON.parseDate("2027-01-01T12:00:00.000Z")!

    private func task(_ id: Int, closed: String?) -> TaskItem {
        TaskItem(id: UUID(), name: "\(id)", closed: true, closingDate: closed.flatMap(JSON.parseDate), list: .closed, serverId: id)
    }

    @Test func theTasksAreGroupedByTheLocalDayOfClosingAndTheUndatedGoLast() {
        let days = ClosingDays.group([
            task(1, closed: "2026-12-31T23:30:00.000Z"),
            task(2, closed: nil),
            task(3, closed: "2026-12-31T22:30:00.000Z"),
            task(4, closed: "2026-12-31T10:00:00.000Z"),
        ], calendar: calendar)
        #expect(days.map { $0.tasks.map(\.serverId) } == [[1], [3, 4], [2]])
        #expect(days.last?.start == nil)
    }

    @Test func theDaysAreTitledLikeInReminders() {
        let ru = Locale(identifier: "ru_RU")
        let title = { (date: String) in ClosingDays.title(of: JSON.parseDate(date)!, now: now, locale: ru, calendar: calendar) }
        #expect(title("2027-01-01T08:00:00.000Z") == "Сегодня")
        #expect(title("2026-12-31T08:00:00.000Z") == "Вчера")
        // The formatter puts a narrow no-break space before "г."
        #expect(title("2026-12-25T08:00:00.000Z").replacing(/\s/, with: " ") == "Пятница, 25 декабря 2026 г.")
    }
}
