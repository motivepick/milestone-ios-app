import Foundation
import Observation

/// The tasks the user sees. Every change shows at once and is rolled back if the back end does not accept it.
@Observable
final class TaskStore {
    struct List: Codable, Equatable {
        var tasks: [TaskItem] = []
        var total = 0
        /// Whether the first page came from the back end (and not only from the cache)
        var isFresh = false

        var hasMore: Bool { tasks.count < total }

        enum CodingKeys: CodingKey { case tasks, total }
    }

    static let pageSize = 40

    private(set) var inbox = List()
    private(set) var closed = List()
    private(set) var loading: Set<TaskListType> = []
    /// The last closed task, while the user may still undo closing it
    private(set) var justClosed: TaskItem?
    var error: String?

    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let cacheURL: URL?
    @ObservationIgnored private let onUnauthorized: () -> Void
    @ObservationIgnored private var nextTemporaryId = -1
    @ObservationIgnored private var changesInFlight = 0

    init(api: APIClient, cacheURL: URL? = TaskStore.defaultCacheURL, onUnauthorized: @escaping () -> Void = {}) {
        self.api = api
        self.cacheURL = cacheURL
        self.onUnauthorized = onUnauthorized
        if let cacheURL, let data = try? Data(contentsOf: cacheURL), let cached = try? JSON.decoder.decode(List.self, from: data) {
            inbox = cached
        }
    }

    static var defaultCacheURL: URL {
        URL.cachesDirectory.appending(path: "inbox.json")
    }

    func list(_ type: TaskListType) -> List {
        type == .inbox ? inbox : closed
    }

    func task(_ id: Int) -> TaskItem? {
        inbox.tasks.first { $0.id == id } ?? closed.tasks.first { $0.id == id }
    }

    // MARK: - Loading

    /// Loads the first page again. The pages loaded further are dropped, like in the web app.
    func refresh(_ type: TaskListType) async {
        guard !loading.contains(type) else { return }
        loading.insert(type)
        defer { loading.remove(type) }
        do {
            let page = try await api.tasks(type, offset: 0, limit: Self.pageSize)
            // A change made meanwhile is not in the page yet, it is better to keep what the user sees
            guard changesInFlight == 0 else { return }
            update(type) { $0 = List(tasks: page.content, total: page.page.totalElements, isFresh: true) }
        } catch {
            handle(error)
        }
    }

    func loadMore(_ type: TaskListType) async {
        let current = list(type)
        guard current.isFresh, current.hasMore, !loading.contains(type) else { return }
        loading.insert(type)
        defer { loading.remove(type) }
        do {
            let page = try await api.tasks(type, offset: current.tasks.count, limit: Self.pageSize)
            update(type) { list in
                let known = Set(list.tasks.map(\.id))
                list.tasks += page.content.filter { !known.contains($0.id) }
                list.total = page.page.totalElements
            }
        } catch {
            handle(error)
        }
    }

    // MARK: - Changes

    func add(name: String, dueDate: Date? = nil) async {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let draft = TaskItem(id: nextTemporaryId, name: name, description: "", dueDate: dueDate, closed: false)
        nextTemporaryId -= 1
        update(.inbox) { $0.tasks.insert(draft, at: 0); $0.total += 1 }
        await change(undo: { $0.update(.inbox) { $0.tasks.removeAll { $0.id == draft.id }; $0.total -= 1 } }) {
            let created = try await $0.create(CreateTaskRequest(name: name, dueDate: dueDate))
            self.replace(draft.id, with: created)
        }
    }

    func close(_ task: TaskItem) async {
        guard !task.isDraft, let index = inbox.tasks.firstIndex(where: { $0.id == task.id }) else { return }
        let closedTask = TaskItem(id: task.id, name: task.name, description: task.description, dueDate: task.dueDate, closed: true, closingDate: .now)
        update(.inbox) { $0.tasks.remove(at: index); $0.total -= 1 }
        update(.closed) { $0.tasks.insert(closedTask, at: 0); $0.total += 1 }
        justClosed = closedTask
        await change(undo: {
            $0.update(.closed) { $0.tasks.removeAll { $0.id == task.id }; $0.total -= 1 }
            $0.update(.inbox) { $0.tasks.insert(task, at: min(index, $0.tasks.count)); $0.total += 1 }
            if $0.justClosed?.id == task.id { $0.justClosed = nil }
        }) {
            try await $0.close(task.id)
        }
    }

    /// The back end puts a reopened task on top of the inbox.
    func reopen(_ task: TaskItem) async {
        if justClosed?.id == task.id { justClosed = nil }
        let index = closed.tasks.firstIndex { $0.id == task.id }
        let open = TaskItem(id: task.id, name: task.name, description: task.description, dueDate: task.dueDate, closed: false)
        update(.closed) { $0.tasks.removeAll { $0.id == task.id }; $0.total -= 1 }
        update(.inbox) { $0.tasks.removeAll { $0.id == task.id }; $0.tasks.insert(open, at: 0); $0.total += 1 }
        await change(undo: {
            $0.update(.inbox) { $0.tasks.removeAll { $0.id == task.id }; $0.total -= 1 }
            $0.update(.closed) { $0.tasks.insert(task, at: min(index ?? 0, $0.tasks.count)); $0.total += 1 }
        }) {
            try await $0.reopen(task.id)
        }
    }

    func undoClosing() async {
        guard let task = justClosed else { return }
        await reopen(task)
    }

    func dismissUndo() { justClosed = nil }

    func delete(_ task: TaskItem) async {
        guard !task.isDraft else { return }
        let type: TaskListType = task.closed ? .closed : .inbox
        guard let index = list(type).tasks.firstIndex(where: { $0.id == task.id }) else { return }
        update(type) { $0.tasks.remove(at: index); $0.total -= 1 }
        await change(undo: { $0.update(type) { $0.tasks.insert(task, at: min(index, $0.tasks.count)); $0.total += 1 } }) {
            try await $0.delete(task.id)
        }
    }

    func update(_ task: TaskItem, _ changes: UpdateTaskRequest) async {
        guard !task.isDraft else { return }
        var changed = task
        if let name = changes.name { changed.name = name }
        if let description = changes.description { changed.description = description }
        if let dueDate = changes.dueDate { changed.dueDate = dueDate }
        if changes.deleteDueDate == true { changed.dueDate = nil }
        guard changed != task else { return }
        replace(task.id, with: changed)
        await change(undo: { $0.replace(task.id, with: task) }) {
            try await $0.update(task.id, changes)
        }
    }

    /// Takes the indices of `List.onMove`: `destination` is the index before the move.
    func move(_ type: TaskListType, from source: IndexSet, to destination: Int) async {
        guard let from = source.first, source.count == 1 else { return }
        let task = list(type).tasks[from]
        let to = destination > from ? destination - 1 : destination
        guard to != from, !task.isDraft else { return }
        let before = list(type).tasks
        update(type) { $0.tasks.move(fromOffsets: source, toOffset: destination) }
        await change(undo: { $0.update(type) { $0.tasks = before } }) {
            try await $0.move(TaskPositionChange(sourceListId: type.rawValue, taskId: task.id, destinationListId: type.rawValue, destinationIndex: to))
        }
    }

    /// Forgets the tasks of the user who logs out.
    func clear() {
        inbox = List()
        closed = List()
        justClosed = nil
        if let cacheURL { try? FileManager.default.removeItem(at: cacheURL) }
    }

    // MARK: - Plumbing

    private func change(undo: (TaskStore) -> Void, _ request: (APIClient) async throws -> Void) async {
        changesInFlight += 1
        defer { changesInFlight -= 1 }
        do {
            try await request(api)
        } catch {
            undo(self)
            handle(error)
        }
    }

    private func replace(_ id: Int, with task: TaskItem) {
        for type in [TaskListType.inbox, .closed] {
            update(type) { list in
                if let index = list.tasks.firstIndex(where: { $0.id == id }) { list.tasks[index] = task }
            }
        }
    }

    private func update(_ type: TaskListType, _ change: (inout List) -> Void) {
        switch type {
        case .inbox:
            change(&inbox)
            save()
        case .closed:
            change(&closed)
        }
    }

    private func save() {
        guard let cacheURL else { return }
        let cached = List(tasks: Array(inbox.tasks.filter { !$0.isDraft }.prefix(Self.pageSize)), total: inbox.total)
        let data = try? JSON.encoder.encode(cached)
        Task.detached(priority: .utility) { try? data?.write(to: cacheURL, options: .atomic) }
    }

    private func handle(_ error: Error) {
        if error as? APIError == .unauthorized {
            clear()
            onUnauthorized()
        } else if (error as? URLError)?.code != .cancelled {
            self.error = error.localizedDescription
        }
    }
}

extension TaskItem {
    /// Not saved on the back end yet
    var isDraft: Bool { id < 0 }
}
