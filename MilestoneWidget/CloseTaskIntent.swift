import AppIntents
import WidgetKit

/// Closes a task right in the widget. The task is closed on the device first, so the widget updates at once,
/// and is sent to the back end now or, if offline, by the app later.
struct CloseTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Close the task"
    static let isDiscoverable = false

    @Parameter(title: "Task")
    var id: String

    init() {}

    init(id: String) { self.id = id }

    func perform() async throws -> some IntentResult {
        guard let api = TasksData.api(), let id = UUID(uuidString: id), let local = try? LocalTasks.shared(),
              let tasks = try? local.all(), tasks.contains(where: { $0.id == id && $0.list != .closed }) else { return .result() }
        _ = try local.make(TaskChange(list: .closed), to: id, among: tasks)
        if local.accountId != nil { try? await SyncEngine(api: api, tasks: local).push() }
        return .result()
    }
}
