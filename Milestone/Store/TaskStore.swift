import Foundation
import Network
import Observation
import WidgetKit

/// The tasks the user sees. They live in a database on the device, so every change shows at once and works offline.
/// The changes are queued and synced in the background, the changes made elsewhere come by themselves.
@Observable
final class TaskStore {
    /// The last change the user may still undo
    struct Undoable: Equatable {
        enum Kind: Equatable {
            case closed
            case moved(from: TaskListType, index: Int, to: TaskListType)
        }

        let task: TaskItem
        let kind: Kind
    }

    private(set) var inbox: [TaskItem] = []
    private(set) var later: [TaskItem] = []
    private(set) var closed: [TaskItem] = []
    /// Whether the tasks came from the back end at least once, so an empty list is really empty
    private(set) var isLoaded = false
    private(set) var undoable: Undoable?
    var error: String?

    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let local: LocalTasks?
    @ObservationIgnored private let onUnauthorized: () -> Void
    @ObservationIgnored private var all: [TaskItem] = []
    @ObservationIgnored private var accountChecked = false
    @ObservationIgnored private var syncing: Task<Void, Never>?
    @ObservationIgnored private var syncAgain = false

    init(api: APIClient, local: LocalTasks? = try? LocalTasks.shared(), onUnauthorized: @escaping () -> Void = {}) {
        self.api = api
        self.local = local
        self.onUnauthorized = onUnauthorized
        if let legacy = SharedWithWidget.legacyInboxURL { try? FileManager.default.removeItem(at: legacy) }
        reload()
    }

    func list(_ type: TaskListType) -> [TaskItem] {
        switch type {
        case .inbox: inbox
        case .later: later
        case .closed: closed
        }
    }

    func task(_ id: UUID) -> TaskItem? { all.first { $0.id == id } }

    /// The open list the task is in
    func openList(of id: UUID) -> TaskListType? {
        task(id).flatMap { $0.list == .closed ? nil : $0.list }
    }

    // MARK: - Syncing

    /// Reads the tasks again, the widget may have changed them
    func reload() {
        guard let local, let tasks = try? local.all() else { return }
        show(tasks)
        isLoaded = isLoaded || local.seq > 0
    }

    /// Syncs now and returns when done. If a sync is running, one more follows it, so the changes made meanwhile are in.
    func sync() async {
        requestSync()
        await syncing?.value
    }

    func requestSync() {
        guard local != nil else { return }
        if syncing != nil {
            syncAgain = true
            return
        }
        syncing = Task {
            repeat {
                syncAgain = false
                await syncOnce()
            } while syncAgain
            syncing = nil
        }
    }

    /// Syncs on every change made elsewhere while the app is open, and when the network is back.
    /// Runs until cancelled, e.g. when the app goes to the background.
    func listen() async {
        async let events: Void = listenToEvents()
        await listenToNetwork()
        await events
    }

    private func listenToNetwork() async {
        let monitor = NWPathMonitor()
        let paths = AsyncStream { continuation in
            monitor.pathUpdateHandler = { continuation.yield($0.status == .satisfied) }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: .main)
        }
        var wasOnline = true
        for await online in paths {
            if online && !wasOnline { requestSync() }
            wasOnline = online
        }
    }

    private func listenToEvents() async {
        var delay: Duration = .seconds(1)
        while !Task.isCancelled {
            do {
                for try await seq in api.events() {
                    delay = .seconds(1)
                    if seq > (local?.seq ?? 0) || local?.hasPending == true { requestSync() }
                }
            } catch APIError.unauthorized {
                handle(APIError.unauthorized)
                return
            } catch {}
            try? await Task.sleep(for: delay)
            delay = min(delay * 2, .seconds(60))
        }
    }

    private func syncOnce() async {
        guard let local else { return }
        let engine = SyncEngine(api: api, tasks: local)
        do {
            if !accountChecked {
                _ = try await engine.checkAccount()
                accountChecked = true
            }
            try await engine.sync()
            reload()
            isLoaded = true
            reloadWidget()
        } catch {
            handle(error)
        }
    }

    // MARK: - Changes

    func add(name: String, dueDate: Date? = nil) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        make(TaskChange(name: name, dueDate: dueDate.map { .set($0) }, list: .inbox), to: UUID())
    }

    func close(_ task: TaskItem) {
        guard task.list != .closed else { return }
        make(TaskChange(list: .closed), to: task.id)
        if let closed = self.task(task.id), closed.list == .closed { undoable = Undoable(task: closed, kind: .closed) }
    }

    /// Goes on top of the inbox, even if it was closed from the later tasks, like on the back end
    func reopen(_ task: TaskItem) {
        if undoable?.task.id == task.id { undoable = nil }
        guard self.task(task.id)?.list == .closed else { return }
        make(TaskChange(list: .inbox), to: task.id)
    }

    func undo() {
        guard let undoable else { return }
        switch undoable.kind {
        case .closed:
            reopen(undoable.task)
        case let .moved(from, index, _):
            self.undoable = nil
            move(undoable.task, to: from, at: index, undoable: false)
        }
    }

    func dismissUndo() { undoable = nil }

    /// Moves the task between the open lists, on top of the other list unless the index is given
    func move(_ task: TaskItem, to destination: TaskListType, at index: Int = 0, undoable: Bool = true) {
        guard destination != .closed, let source = openList(of: task.id), source != destination,
              let from = list(source).firstIndex(where: { $0.id == task.id }) else { return }
        // On top the back end finds the key itself, the same key given by two devices would tie the tasks
        make(TaskChange(list: destination, orderKey: index == 0 ? nil : key(in: list(destination), at: index)), to: task.id)
        if undoable { self.undoable = Undoable(task: task, kind: .moved(from: source, index: from, to: destination)) }
    }

    func delete(_ task: TaskItem) {
        if undoable?.task.id == task.id { undoable = nil }
        make(TaskChange(deleted: true), to: task.id)
    }

    func update(_ task: TaskItem, _ change: TaskChange) {
        guard let current = self.task(task.id), change.applied(to: current, id: task.id, at: .now, among: all) != current else { return }
        make(change, to: task.id)
    }

    /// Takes the indices of `List.onMove`: `destination` is the index before the move
    func move(_ type: TaskListType, from source: IndexSet, to destination: Int) {
        guard let from = source.first, source.count == 1 else { return }
        var tasks = list(type)
        let task = tasks[from]
        tasks.remove(at: from)
        let to = destination > from ? destination - 1 : destination
        guard to != from, let key = key(in: tasks, at: to) else { return }
        make(TaskChange(orderKey: key), to: task.id)
    }

    /// Sends what is not sent yet, e.g. before logging out. False if some changes are still not sent.
    func pushPending() async -> Bool {
        guard let local else { return true }
        try? await SyncEngine(api: api, tasks: local).push()
        return !local.hasPending
    }

    /// Forgets the tasks of the user who logs out. A sync running meanwhile brings nothing back, see `LocalTasks.generation`.
    func clear() {
        try? local?.wipe()
        accountChecked = false
        show([])
        undoable = nil
        isLoaded = false
        reloadWidget()
    }

    // MARK: - Plumbing

    private func make(_ change: TaskChange, to id: UUID) {
        do {
            if let local {
                show(try local.make(change, to: id, among: all))
            } else if let changed = change.applied(to: task(id), id: id, at: .now, among: all) {
                show(all.filter { $0.id != id } + [changed])
            }
        } catch {
            self.error = error.localizedDescription
            return
        }
        reloadWidget()
        requestSync()
    }

    /// A key that puts a task at the index of the other tasks. If the neighbours have equal keys, e.g. given on two
    /// devices at once, there is no key between them, so the next greater key is taken instead.
    private func key(in tasks: [TaskItem], at index: Int) -> String? {
        let index = min(index, tasks.count)
        let previous = index > 0 ? tasks[index - 1].orderKey.flatMap { OrderKeys.isValid($0) ? $0 : nil } : nil
        let next = tasks[index...].lazy.compactMap(\.orderKey)
            .first { key in OrderKeys.isValid(key) && previous.map { OrderKeys.less($0, key) } ?? true }
        return try? OrderKeys.between(previous, next)
    }

    private func show(_ tasks: [TaskItem]) {
        all = tasks
        let sorted = tasks.sorted(by: TaskItem.inOrder)
        inbox = sorted.filter { $0.list == .inbox }
        later = sorted.filter { $0.list == .later }
        closed = sorted.filter { $0.list == .closed }
    }

    private func reloadWidget() {
        WidgetCenter.shared.reloadTimelines(ofKind: SharedWithWidget.tasksWidgetKind)
    }

    private func handle(_ error: Error) {
        if error as? APIError == .unauthorized {
            onUnauthorized()
        } else if case .status(let code) = error as? APIError, (400..<500).contains(code) {
            self.error = error.localizedDescription
        }
        // Offline or the back end is down: the changes wait in the queue
    }
}
