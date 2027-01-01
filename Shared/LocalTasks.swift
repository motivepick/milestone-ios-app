import Foundation

/// A change of a task made on a device. Only the set fields change, as in the commands of `POST /sync`.
nonisolated struct TaskChange: Codable, Equatable, Sendable {
    enum DueDate: Equatable, Sendable {
        case set(Date)
        case remove
    }

    var name: String?
    var description: String?
    var dueDate: DueDate?
    /// Without `orderKey` the task goes on top of the list, like on the back end
    var list: TaskListType?
    var orderKey: String?
    var deleted: Bool?

    enum CodingKeys: CodingKey { case name, description, dueDate, list, orderKey, deleted }

    init(name: String? = nil, description: String? = nil, dueDate: DueDate? = nil, list: TaskListType? = nil, orderKey: String? = nil, deleted: Bool? = nil) {
        self.name = name
        self.description = description
        self.dueDate = dueDate
        self.list = list
        self.orderKey = orderKey
        self.deleted = deleted
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        if container.contains(.dueDate) {
            dueDate = try container.decodeNil(forKey: .dueDate) ? .remove : .set(container.decode(Date.self, forKey: .dueDate))
        }
        list = try container.decodeIfPresent(TaskListType.self, forKey: .list)
        orderKey = try container.decodeIfPresent(String.self, forKey: .orderKey)
        deleted = try container.decodeIfPresent(Bool.self, forKey: .deleted)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encodeIfPresent(description, forKey: .description)
        switch dueDate {
        case .set(let date): try container.encode(date, forKey: .dueDate)
        case .remove: try container.encodeNil(forKey: .dueDate)
        case nil: break
        }
        try container.encodeIfPresent(list, forKey: .list)
        try container.encodeIfPresent(orderKey, forKey: .orderKey)
        try container.encodeIfPresent(deleted, forKey: .deleted)
    }

    /// The task after the change, nil if it is deleted. A new task goes on top of the inbox unless the list is given.
    func applied(to task: TaskItem?, id: UUID, at date: Date, among tasks: [TaskItem]) -> TaskItem? {
        if deleted == true { return nil }
        var changed: TaskItem
        if let task {
            changed = task
        } else {
            guard let name else { return nil }
            changed = TaskItem(id: id, name: name)
        }
        if let name { changed.name = name }
        if let description { changed.description = description }
        switch dueDate {
        case .set(let date): changed.dueDate = date
        case .remove: changed.dueDate = nil
        case nil: break
        }
        let destination = list ?? (task == nil ? .inbox : changed.list)
        if destination != changed.list || task == nil {
            if destination == .closed {
                changed.closed = true
                changed.closingDate = date
            } else if changed.list == .closed {
                changed.closed = false
                changed.closingDate = nil
            }
            changed.list = destination
            changed.orderKey = orderKey ?? Self.keyOnTop(of: tasks.filter { $0.list == destination && $0.id != id })
        } else if let orderKey {
            changed.orderKey = orderKey
        }
        return changed
    }

    private static func keyOnTop(of tasks: [TaskItem]) -> String {
        let first = tasks.compactMap(\.orderKey).filter(OrderKeys.isValid).min(by: OrderKeys.less)
        return (try? OrderKeys.between(nil, first)) ?? "a0"
    }
}

/// A change waiting to be sent, see `POST /sync`
nonisolated struct SyncCommand: Codable, Equatable, Sendable {
    let commandId: UUID
    let taskId: UUID
    /// The number of the last change of the back end the device had seen when the change was made
    let baseSeq: Int
    let changedAt: Date
    let changes: TaskChange
}

nonisolated struct SyncRequest: Encodable, Sendable {
    let commands: [SyncCommand]
}

nonisolated struct SyncResult: Decodable, Sendable {
    struct CommandResult: Decodable, Sendable {
        let commandId: UUID
        let status: String
    }

    let seq: Int
    let results: [CommandResult]
}

/// What changed on the back end, see `GET /sync`
nonisolated struct SyncChanges: Decodable, Sendable {
    struct SyncedTask: Decodable, Sendable {
        let id: Int
        let uuid: UUID
        let name: String
        let description: String
        let dueDate: Date?
        let closed: Bool
        let closingDate: Date?
        let listId: Int?
        let orderKey: String?
        let deleted: Bool
    }

    struct SyncedList: Decodable, Sendable {
        let id: Int
        let type: String
    }

    let seq: Int
    let full: Bool
    let tasks: [SyncedTask]
    let lists: [SyncedList]
}

/// All the tasks of the user on the device and the changes not sent yet. A change is saved with its command in one
/// transaction, so it is either sent some day or not made at all.
nonisolated final class LocalTasks: Sendable {
    let database: LocalDatabase

    init(database: LocalDatabase) throws {
        self.database = database
        try migrate()
    }

    /// The database of the App Group, shared with the widget
    static func shared() throws -> LocalTasks {
        try LocalTasks(database: LocalDatabase(url: SharedWithWidget.databaseURL))
    }

    func all() throws -> [TaskItem] {
        try database.query("SELECT * FROM task").compactMap(Self.task)
    }

    /// The number of the last change of the back end the device has
    var seq: Int { (try? meta("seq")).flatMap { $0 }.flatMap(Int.init) ?? 0 }

    var lastPulledAt: Date? { (try? meta("lastPulledAt")).flatMap { $0 }.flatMap(Double.init).map(Date.init(timeIntervalSince1970:)) }

    var accountId: String? {
        get { (try? meta("accountId")).flatMap { $0 } }
        set { try? setMeta("accountId", newValue) }
    }

    /// Changes the task, queues the change for the back end and returns the tasks after it. The neighbours a new key
    /// is made among are the given tasks, the task itself is read from the database, the widget may have changed it.
    func make(_ change: TaskChange, to id: UUID, at date: Date = .now, among tasks: [TaskItem]) throws -> [TaskItem] {
        try database.transaction {
            let saved = try database.query("SELECT * FROM task WHERE uuid = ?", [.text(id.uuidString)]).first.flatMap(Self.task)
            let changed = change.applied(to: saved ?? tasks.first { $0.id == id }, id: id, at: date, among: tasks)
            if let changed { try save(changed) } else { try database.execute("DELETE FROM task WHERE uuid = ?", [.text(id.uuidString)]) }
            let command = SyncCommand(commandId: UUID(), taskId: id, baseSeq: seq, changedAt: date, changes: change)
            try database.execute(
                "INSERT INTO outbox (command_id, command) VALUES (?, ?)",
                [.text(command.commandId.uuidString), .text(String(decoding: try JSON.encoder.encode(command), as: UTF8.self))]
            )
            var after = tasks.filter { $0.id != id }
            if let changed { after.append(changed) }
            return after
        }
    }

    func pending(limit: Int = 100) throws -> [SyncCommand] {
        try database.query("SELECT command FROM outbox ORDER BY id LIMIT ?", [.integer(Int64(limit))]).compactMap(Self.command)
    }

    var hasPending: Bool { ((try? database.query("SELECT 1 FROM outbox LIMIT 1")) ?? []).isEmpty == false }

    func removeSent(_ commandIds: [UUID]) throws {
        try database.transaction {
            for id in commandIds {
                try database.execute("DELETE FROM outbox WHERE command_id = ?", [.text(id.uuidString)])
            }
        }
    }

    /// Grows on every wipe, so the changes pulled before it are not taken after it, e.g. of the user who logged out
    var generation: Int { (try? meta("generation")).flatMap { $0 }.flatMap(Int.init) ?? 0 }

    /// Takes the tasks of the back end, then makes again the changes it has not got yet. The changes older than the ones
    /// on the device are skipped: the app and the widget may pull at the same time, and the answers may come in any order.
    func apply(_ changes: SyncChanges, pulledIn generation: Int? = nil, at date: Date = .now) throws {
        try database.transaction {
            guard generation.map({ $0 == self.generation }) ?? true, changes.seq >= seq else { return }
            for list in changes.lists {
                try database.execute("INSERT OR REPLACE INTO task_list (id, type) VALUES (?, ?)", [.integer(Int64(list.id)), .text(list.type)])
            }
            let lists = Dictionary(uniqueKeysWithValues: try database.query("SELECT id, type FROM task_list").compactMap { row -> (Int, TaskListType)? in
                guard let id = row["id"]?.integer, let type = row["type"]?.text.flatMap(TaskListType.init(rawValue:)) else { return nil }
                return (Int(id), type)
            })
            var tasks = changes.full ? [:] : Dictionary(uniqueKeysWithValues: try all().map { ($0.id, $0) })
            for synced in changes.tasks {
                // A task of another list, e.g. of a custom one the app does not show
                guard !synced.deleted, let list = synced.listId.flatMap({ lists[$0] }) else {
                    tasks[synced.uuid] = nil
                    continue
                }
                tasks[synced.uuid] = TaskItem(
                    id: synced.uuid, name: synced.name, description: synced.description, dueDate: synced.dueDate, closed: synced.closed,
                    closingDate: synced.closingDate, list: list, orderKey: synced.orderKey, serverId: synced.id
                )
            }
            for command in try database.query("SELECT command FROM outbox ORDER BY id").compactMap(Self.command) {
                tasks[command.taskId] = command.changes.applied(to: tasks[command.taskId], id: command.taskId, at: command.changedAt, among: Array(tasks.values))
            }
            try database.execute("DELETE FROM task")
            for task in tasks.values { try save(task) }
            try setMeta("seq", String(changes.seq))
            try setMeta("lastPulledAt", String(date.timeIntervalSince1970))
        }
    }

    /// Forgets the tasks and the changes, e.g. of the user who logged out
    func wipe() throws {
        try database.transaction {
            let next = generation + 1
            for table in ["task", "outbox", "task_list", "meta"] { try database.execute("DELETE FROM \(table)") }
            try setMeta("generation", String(next))
        }
    }

    // MARK: - Plumbing

    private func save(_ task: TaskItem) throws {
        try database.execute(
            """
            INSERT OR REPLACE INTO task (uuid, server_id, name, description, due_date, closed, closing_date, list, order_key)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            [.text(task.id.uuidString), .init(task.serverId), .text(task.name), .text(task.description), .init(task.dueDate),
             .init(task.closed), .init(task.closingDate), .text(task.list.rawValue), .init(task.orderKey)]
        )
    }

    private static func task(_ row: LocalDatabase.Row) -> TaskItem? {
        guard let id = row["uuid"]?.text.flatMap(UUID.init(uuidString:)), let name = row["name"]?.text,
              let list = row["list"]?.text.flatMap(TaskListType.init(rawValue:)) else { return nil }
        return TaskItem(
            id: id, name: name, description: row["description"]?.text ?? "",
            dueDate: row["due_date"]?.real.map(Date.init(timeIntervalSince1970:)), closed: row["closed"]?.integer == 1,
            closingDate: row["closing_date"]?.real.map(Date.init(timeIntervalSince1970:)), list: list,
            orderKey: row["order_key"]?.text, serverId: row["server_id"]?.integer.map(Int.init)
        )
    }

    private static func command(_ row: LocalDatabase.Row) -> SyncCommand? {
        row["command"]?.text.flatMap { try? JSON.decoder.decode(SyncCommand.self, from: Data($0.utf8)) }
    }

    private func meta(_ key: String) throws -> String? {
        try database.query("SELECT value FROM meta WHERE key = ?", [.text(key)]).first?["value"]?.text
    }

    private func setMeta(_ key: String, _ value: String?) throws {
        if let value {
            try database.execute("INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)", [.text(key), .text(value)])
        } else {
            try database.execute("DELETE FROM meta WHERE key = ?", [.text(key)])
        }
    }

    private func migrate() throws {
        guard database.userVersion < 1 else { return }
        try database.transaction {
            try database.execute("""
                CREATE TABLE IF NOT EXISTS task (
                    uuid TEXT PRIMARY KEY, server_id INTEGER, name TEXT NOT NULL, description TEXT NOT NULL, due_date REAL,
                    closed INTEGER NOT NULL, closing_date REAL, list TEXT NOT NULL, order_key TEXT
                )
                """)
            try database.execute("CREATE TABLE IF NOT EXISTS outbox (id INTEGER PRIMARY KEY AUTOINCREMENT, command_id TEXT NOT NULL UNIQUE, command TEXT NOT NULL)")
            try database.execute("CREATE TABLE IF NOT EXISTS task_list (id INTEGER PRIMARY KEY, type TEXT NOT NULL)")
            try database.execute("CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT)")
        }
        database.userVersion = 1
    }
}
