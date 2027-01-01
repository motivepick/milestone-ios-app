import Foundation

/// What the app shares with the widget. The token is in the shared Keychain group, the first tasks in a file of the App Group.
nonisolated enum SharedWithWidget {
    static let appGroup = "group.com.yaskovdev.milestone"
    static let tasksWidgetKind = "Tasks"

    static var inboxURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appending(path: "inbox.json")
    }

    private static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    /// The app may run against a local back end, the widget follows it
    static var baseURL: URL {
        get { defaults?.string(forKey: "baseURL").flatMap(URL.init(string:)) ?? APIClient.defaultBaseURL }
        set { defaults?.set(newValue.absoluteString, forKey: "baseURL") }
    }
}

/// The first tasks of the inbox as the app saw them last. The app writes them as `TaskStore.List`, the keys are the same.
nonisolated struct InboxSnapshot: Codable, Equatable, Sendable {
    var tasks: [TaskItem] = []
    var total = 0

    static func read(from url: URL? = SharedWithWidget.inboxURL) -> InboxSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSON.decoder.decode(InboxSnapshot.self, from: data)
    }

    func write(to url: URL? = SharedWithWidget.inboxURL) throws {
        guard let url else { return }
        try JSON.encoder.encode(self).write(to: url, options: .atomic)
    }

    func removing(_ id: Int) -> InboxSnapshot {
        guard tasks.contains(where: { $0.id == id }) else { return self }
        return InboxSnapshot(tasks: tasks.filter { $0.id != id }, total: max(total - 1, 0))
    }
}

/// The links the widget opens the app with
nonisolated enum DeepLink: Equatable, Sendable {
    case newTask
    case task(Int)

    static let scheme = "milestone"

    init?(_ url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        switch url.host() {
        case "new-task": self = .newTask
        case "task": guard let id = Int(url.lastPathComponent) else { return nil }; self = .task(id)
        default: return nil
        }
    }

    var url: URL {
        switch self {
        case .newTask: URL(string: "\(Self.scheme)://new-task")!
        case .task(let id): URL(string: "\(Self.scheme)://task/\(id)")!
        }
    }
}
