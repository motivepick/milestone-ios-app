import Foundation

/// What the app shares with the widget. The token is in the shared Keychain group, the tasks in a database of the App Group.
nonisolated enum SharedWithWidget {
    static let appGroup = "group.com.yaskovdev.milestone"
    static let tasksWidgetKind = "Tasks"

    static var databaseURL: URL {
        (FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) ?? .applicationSupportDirectory).appending(path: "tasks.sqlite")
    }

    /// The first page of the inbox the app used to keep before the database
    static var legacyInboxURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appending(path: "inbox.json")
    }

    private static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    /// The app may run against a local back end, the widget follows it
    static var baseURL: URL {
        get { defaults?.string(forKey: "baseURL").flatMap(URL.init(string:)) ?? APIClient.defaultBaseURL }
        set { defaults?.set(newValue.absoluteString, forKey: "baseURL") }
    }
}

/// The open tasks of the inbox in their order, what the widget shows
nonisolated struct Inbox: Equatable, Sendable {
    var tasks: [TaskItem] = []

    init(tasks: [TaskItem]) { self.tasks = tasks }

    init(all: [TaskItem]) { tasks = all.filter { $0.list == .inbox }.sorted(by: TaskItem.inOrder) }
}

/// The links the widget opens the app with
nonisolated enum DeepLink: Equatable, Sendable {
    case newTask
    case task(UUID)

    static let scheme = "milestone"

    init?(_ url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        switch url.host() {
        case "new-task": self = .newTask
        case "task": guard let id = UUID(uuidString: url.lastPathComponent) else { return nil }; self = .task(id)
        default: return nil
        }
    }

    var url: URL {
        switch self {
        case .newTask: URL(string: "\(Self.scheme)://new-task")!
        case .task(let id): URL(string: "\(Self.scheme)://task/\(id.uuidString)")!
        }
    }
}
