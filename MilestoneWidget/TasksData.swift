import Foundation
import WidgetKit

/// The tasks the widget shows. `inbox` is nil while the user is logged out of the app.
struct TasksEntry: TimelineEntry {
    let date: Date
    let inbox: InboxSnapshot?

    static let sample = TasksEntry(date: .now, inbox: InboxSnapshot(tasks: [
        TaskItem(id: 1, name: String(localized: "Buy milk"), dueDate: DueDates.today(), closed: false),
        TaskItem(id: 2, name: String(localized: "Call the dentist"), dueDate: DueDates.tomorrow(), closed: false),
        TaskItem(id: 3, name: String(localized: "Plan the trip"), closed: false),
    ], total: 3))
}

nonisolated enum TasksData {
    /// The app saves the tasks after every change and reloads the widget. Fetching them then may bring back
    /// a task the back end has not closed yet, so a recent file is trusted and only an old one is refreshed.
    static let trustedFor: TimeInterval = 5 * 60

    static func api() -> APIClient? {
        guard Keychain.read("token") != nil else { return nil }
        return APIClient(baseURL: SharedWithWidget.baseURL) { Keychain.read("token") }
    }

    static func load(now: Date = .now) async -> InboxSnapshot? {
        guard let api = api() else { return nil }
        let cached = InboxSnapshot.read()
        if let cached, let saved = savedAt(), now.timeIntervalSince(saved) < trustedFor { return cached }
        do {
            let page = try await api.tasks(.inbox, offset: 0, limit: 40)
            let fresh = InboxSnapshot(tasks: page.content, total: page.page.totalElements)
            try? fresh.write()
            return fresh
        } catch {
            return cached ?? InboxSnapshot()
        }
    }

    private static func savedAt() -> Date? {
        guard let url = SharedWithWidget.inboxURL else { return nil }
        return try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }
}

struct TasksProvider: TimelineProvider {
    func placeholder(in context: Context) -> TasksEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (TasksEntry) -> Void) {
        let inbox = InboxSnapshot.read()
        completion(context.isPreview && (inbox?.tasks.isEmpty ?? true) ? .sample : TasksEntry(date: .now, inbox: inbox))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TasksEntry>) -> Void) {
        let completion = UncheckedSendable(completion)
        Task {
            let inbox = await TasksData.load()
            let now = Date.now
            // "Tomorrow" becomes "today" at midnight
            let midnight = DueDates.calendar().startOfDay(for: DueDates.tomorrow(now: now))
            let entries = [TasksEntry(date: now, inbox: inbox), TasksEntry(date: midnight, inbox: inbox)]
            completion.value(Timeline(entries: entries, policy: .after(min(midnight, now.addingTimeInterval(30 * 60)))))
        }
    }
}

/// WidgetKit calls the completion from any thread
private struct UncheckedSendable<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}
