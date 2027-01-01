import AppIntents
import WidgetKit

/// Closes a task right in the widget. The task disappears from the saved tasks first, so the widget updates at once.
struct CloseTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Close the task"
    static let isDiscoverable = false

    @Parameter(title: "Task")
    var id: Int

    init() {}

    init(id: Int) { self.id = id }

    func perform() async throws -> some IntentResult {
        guard let api = TasksData.api() else { return .result() }
        let before = InboxSnapshot.read()
        try? before?.removing(id).write()
        do {
            try await api.close(id)
        } catch {
            try? before?.write()
            throw error
        }
        return .result()
    }
}
