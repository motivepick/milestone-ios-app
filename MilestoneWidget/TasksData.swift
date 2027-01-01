import Foundation
import WidgetKit

/// The tasks the widget shows. `inbox` is nil while the user is logged out of the app.
struct TasksEntry: TimelineEntry {
    let date: Date
    let inbox: Inbox?

    static let sample = TasksEntry(date: .now, inbox: Inbox(tasks: [
        TaskItem(id: UUID(), name: String(localized: "Buy milk"), dueDate: DueDates.today()),
        TaskItem(id: UUID(), name: String(localized: "Call the dentist"), dueDate: DueDates.tomorrow()),
        TaskItem(id: UUID(), name: String(localized: "Plan the trip")),
    ]))
}

nonisolated enum TasksData {
    /// The app syncs while it is open and reloads the widget after every change, so recent tasks are trusted
    /// and only old ones are synced, which saves the widget's budget of time
    static let trustedFor: TimeInterval = 5 * 60

    static func api() -> APIClient? {
        guard Keychain.read("token") != nil else { return nil }
        return APIClient(baseURL: SharedWithWidget.baseURL) { Keychain.read("token") }
    }

    /// The tasks on the device, nil while the user is logged out
    static func read() -> Inbox? {
        guard api() != nil, let local = try? LocalTasks.shared(), let tasks = try? local.all() else { return nil }
        return Inbox(all: tasks)
    }

    static func load(now: Date = .now) async -> Inbox? {
        guard let api = api(), let local = try? LocalTasks.shared() else { return nil }
        // The app checks whose tasks these are first, the widget leaves it to the app
        if local.accountId != nil, local.hasPending || local.lastPulledAt.map({ now.timeIntervalSince($0) >= trustedFor }) ?? true {
            try? await SyncEngine(api: api, tasks: local).sync()
        }
        return (try? local.all()).map(Inbox.init(all:))
    }
}

struct TasksProvider: TimelineProvider {
    func placeholder(in context: Context) -> TasksEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (TasksEntry) -> Void) {
        let inbox = TasksData.read()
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
