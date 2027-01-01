import Foundation
import Testing
@testable import Milestone

/// The back end of `POST /sync` and `GET /sync`: applies every command and answers the pulls with the given changes
nonisolated final class FakeBackEnd: @unchecked Sendable {
    private let lock = NSLock()
    private var _commands: [SyncCommand] = []
    private var _changes: String
    private var _accountId: String
    private var _status: Int? = nil

    init(changes: String = FakeBackEnd.changes(), accountId: String = "1") {
        _changes = changes
        _accountId = accountId
    }

    var commands: [SyncCommand] { lock.withLock { _commands } }
    var changes: String {
        get { lock.withLock { _changes } }
        set { lock.withLock { _changes = newValue } }
    }
    var accountId: String {
        get { lock.withLock { _accountId } }
        set { lock.withLock { _accountId = newValue } }
    }
    /// Every request fails with it, e.g. 401
    var status: Int? {
        get { lock.withLock { _status } }
        set { lock.withLock { _status = newValue } }
    }

    func handle(_ request: URLRequest) -> (Int, [String: String], String) {
        if let status { return (status, [:], "") }
        let path = request.url!.path()
        if path.hasSuffix("/user") { return (200, [:], #"{"accountId":"\#(accountId)","name":"","temporary":true}"#) }
        if path.hasSuffix("/sync") && request.httpMethod == "POST" {
            let sent = try! JSON.decoder.decode(Commands.self, from: request.httpBody!).commands
            lock.withLock { _commands += sent }
            let results = sent.map { #"{"commandId":"\#($0.commandId)","status":"APPLIED"}"# }
            return (200, [:], #"{"seq":100,"results":[\#(results.joined(separator: ","))]}"#)
        }
        if path.hasSuffix("/sync") { return (200, [:], changes) }
        return (404, [:], "")
    }

    private struct Commands: Decodable { let commands: [SyncCommand] }

    static let inboxId = 1, laterId = 2, closedId = 3

    static func changes(seq: Int = 100, full: Bool = true, _ tasks: [String] = []) -> String {
        let lists = #"[{"id":1,"type":"INBOX"},{"id":2,"type":"LATER"},{"id":3,"type":"CLOSED"}]"#
        return #"{"seq":\#(seq),"full":\#(full),"tasks":[\#(tasks.joined(separator: ","))],"lists":\#(lists)}"#
    }

    static func task(_ id: Int, _ uuid: UUID, name: String? = nil, list: Int = inboxId, key: String, deleted: Bool = false) -> String {
        let closed = list == closedId
        return #"{"id":\#(id),"uuid":"\#(uuid)","name":"\#(name ?? "Task \(id)")","description":"","dueDate":null,"closed":\#(closed),"closingDate":\#(closed ? #""2027-01-01T00:00:00.000Z""# : "null"),"listId":\#(list),"orderKey":"\#(key)","deleted":\#(deleted)}"#
    }
}

private func memory() throws -> LocalTasks { try LocalTasks(database: LocalDatabase(url: nil)) }

struct TaskChangeTests {
    private let now = Date(timeIntervalSince1970: 1_000)

    @Test func aClosedTaskGoesOnTopOfTheClosedOnesAndComesBackOnTopOfTheInbox() throws {
        let tasks = [
            TaskItem(id: UUID(), name: "a", orderKey: "a0"),
            TaskItem(id: UUID(), name: "b", orderKey: "a1"),
            TaskItem(id: UUID(), name: "c", closed: true, list: .closed, orderKey: "a0"),
        ]
        let closed = try #require(TaskChange(list: .closed).applied(to: tasks[1], id: tasks[1].id, at: now, among: tasks))
        #expect(closed.closed && closed.closingDate == now && closed.list == .closed)
        #expect(OrderKeys.less(closed.orderKey!, "a0"))

        let reopened = try #require(TaskChange(list: .inbox).applied(to: closed, id: closed.id, at: now, among: tasks))
        #expect(!reopened.closed && reopened.closingDate == nil && reopened.list == .inbox)
        #expect(OrderKeys.less(reopened.orderKey!, "a0"))
    }

    @Test func aChangeOfAnUnknownTaskWithoutANameMakesNoTask() {
        #expect(TaskChange(list: .closed).applied(to: nil, id: UUID(), at: now, among: []) == nil)
        #expect(TaskChange(name: "a").applied(to: nil, id: UUID(), at: now, among: [])?.list == .inbox)
    }
}

struct LocalTasksTests {
    @Test func aChangeIsSavedWithItsCommand() throws {
        let local = try memory()
        let id = UUID()
        let tasks = try local.make(TaskChange(name: "Milk"), to: id, among: [])
        #expect(tasks.map(\.name) == ["Milk"])
        #expect(try local.all() == tasks)
        let command = try #require(try local.pending().first)
        #expect(command.taskId == id && command.changes == TaskChange(name: "Milk") && command.baseSeq == 0)
    }

    @Test func aFullSnapshotForgetsTheTasksTheBackEndDoesNotHave() throws {
        let local = try memory()
        let kept = UUID(), gone = UUID()
        try local.apply(try decode(FakeBackEnd.changes(seq: 5, [FakeBackEnd.task(1, kept, key: "a0"), FakeBackEnd.task(2, gone, key: "a1")])))
        try local.apply(try decode(FakeBackEnd.changes(seq: 7, [FakeBackEnd.task(1, kept, key: "a0")])))
        #expect(try local.all().map(\.id) == [kept])
        #expect(local.seq == 7)
    }

    @Test func aDeletedTaskAndATaskOfAnotherListLeaveTheDevice() throws {
        let local = try memory()
        let deleted = UUID(), custom = UUID(), kept = UUID()
        try local.apply(try decode(FakeBackEnd.changes(seq: 5, [FakeBackEnd.task(1, deleted, key: "a0"), FakeBackEnd.task(2, kept, key: "a1")])))
        try local.apply(try decode(FakeBackEnd.changes(seq: 6, full: false, [
            FakeBackEnd.task(1, deleted, key: "a0", deleted: true), FakeBackEnd.task(3, custom, list: 42, key: "a0"),
        ])))
        #expect(try local.all().map(\.id) == [kept])
    }

    @Test func theChangesNotSentYetAreMadeAgainOnTopOfThePulledTasks() throws {
        let local = try memory()
        let id = UUID()
        try local.apply(try decode(FakeBackEnd.changes(seq: 5, [FakeBackEnd.task(1, id, key: "a0")])))
        _ = try local.make(TaskChange(list: .closed), to: id, among: try local.all())
        // The back end has not got the close yet and renamed the task meanwhile
        try local.apply(try decode(FakeBackEnd.changes(seq: 6, full: false, [FakeBackEnd.task(1, id, name: "Renamed", key: "a0")])))
        let task = try #require(try local.all().first)
        #expect(task.name == "Renamed" && task.list == .closed && task.serverId == 1)
    }

    @Test func olderChangesAfterNewerOnesAreSkipped() throws {
        let local = try memory()
        let id = UUID()
        try local.apply(try decode(FakeBackEnd.changes(seq: 7, [FakeBackEnd.task(1, id, name: "New", key: "a0")])))
        try local.apply(try decode(FakeBackEnd.changes(seq: 6, full: false, [FakeBackEnd.task(1, id, name: "Old", key: "a0")])))
        #expect(try local.all().map(\.name) == ["New"])
        #expect(local.seq == 7)
    }

    @Test func onlyTheSentCommandsLeaveTheQueue() throws {
        let local = try memory()
        _ = try local.make(TaskChange(name: "a"), to: UUID(), among: [])
        _ = try local.make(TaskChange(name: "b"), to: UUID(), among: try local.all())
        let first = try local.pending()[0]
        try local.removeSent([first.commandId])
        #expect(try local.pending().map(\.changes.name) == ["b"])
    }

    private func decode(_ json: String) throws -> SyncChanges { try JSON.decoder.decode(SyncChanges.self, from: Data(json.utf8)) }
}

struct SyncEngineTests {
    @Test func theChangesAreSentBeforeTheNewOnesAreTaken() async throws {
        let backEnd = FakeBackEnd()
        let (api, requests) = StubProtocol.api(backEnd.handle)
        let local = try memory()
        let id = UUID()
        _ = try local.make(TaskChange(name: "Milk"), to: id, among: [])
        backEnd.changes = FakeBackEnd.changes(seq: 100, [FakeBackEnd.task(7, id, name: "Milk", key: "a0")])

        try await SyncEngine(api: api, tasks: local).sync()

        #expect(requests().map { "\($0.httpMethod!) \($0.url!.path())\($0.url!.query().map { "?\($0)" } ?? "")" } == ["POST /api/sync", "GET /api/sync?since=0"])
        #expect(backEnd.commands.map(\.taskId) == [id])
        #expect(!local.hasPending)
        #expect(try local.all().map(\.serverId) == [7])
        #expect(local.seq == 100)
    }

    @Test func theTasksPulledWhileTheUserLoggedOutAreNotTaken() async throws {
        let local = try memory()
        let backEnd = FakeBackEnd(changes: FakeBackEnd.changes(seq: 100, [FakeBackEnd.task(1, UUID(), key: "a0")]))
        let (api, _) = StubProtocol.api { request in
            if request.httpMethod == "GET" { try! local.wipe() }
            return backEnd.handle(request)
        }

        try await SyncEngine(api: api, tasks: local).sync()

        #expect(try local.all().isEmpty)
        #expect(local.seq == 0)
    }

    @Test func theTasksOfAnotherAccountAreForgottenAndTheOnesOfNoOneYetAreKept() async throws {
        let backEnd = FakeBackEnd(accountId: "1")
        let (api, _) = StubProtocol.api(backEnd.handle)
        let local = try memory()
        _ = try local.make(TaskChange(name: "Made offline"), to: UUID(), among: [])
        let engine = SyncEngine(api: api, tasks: local)

        _ = try await engine.checkAccount()
        #expect(local.hasPending)

        backEnd.accountId = "2"
        _ = try await engine.checkAccount()
        #expect(!local.hasPending)
        #expect(try local.all().isEmpty)
        #expect(local.accountId == "2")
    }

    @Test func aCommandWhoseResponseIsLostIsSentAgainAsItWas() async throws {
        let backEnd = FakeBackEnd()
        let (api, _) = StubProtocol.api { request in
            let first = backEnd.commands.isEmpty
            let response = backEnd.handle(request)
            return first && request.httpMethod == "POST" ? (503, [:], "") : response
        }
        let local = try memory()
        _ = try local.make(TaskChange(name: "Milk"), to: UUID(), among: [])
        let engine = SyncEngine(api: api, tasks: local)

        await #expect(throws: (any Error).self) { try await engine.sync() }
        #expect(local.hasPending)
        try await engine.sync()

        #expect(!local.hasPending)
        #expect(backEnd.commands.count == 2)
        #expect(backEnd.commands[0].commandId == backEnd.commands[1].commandId)
    }

    @Test func aChangeMadeWhileTheChangesAreBeingSentIsSentToo() async throws {
        let backEnd = FakeBackEnd()
        let local = try memory()
        let id = UUID()
        let (api, _) = StubProtocol.api { request in
            if request.httpMethod == "POST" && backEnd.commands.isEmpty { _ = try! local.make(TaskChange(name: "Oat milk"), to: id, among: []) }
            return backEnd.handle(request)
        }
        _ = try local.make(TaskChange(name: "Milk"), to: id, among: [])

        try await SyncEngine(api: api, tasks: local).sync()

        #expect(backEnd.commands.map(\.changes) == [TaskChange(name: "Milk"), TaskChange(name: "Oat milk")])
        #expect(!local.hasPending)
    }
}

struct TaskStoreTests {
    private static func store(_ backEnd: FakeBackEnd, onUnauthorized: @escaping () -> Void = {}) throws -> (TaskStore, LocalTasks) {
        let (api, _) = StubProtocol.api(backEnd.handle)
        let local = try memory()
        return (TaskStore(api: api, local: local, onUnauthorized: onUnauthorized), local)
    }

    private static func inbox(_ count: Int) -> (FakeBackEnd, [UUID]) {
        let ids = (0..<count).map { _ in UUID() }
        let tasks = ids.enumerated().map { FakeBackEnd.task($0.offset + 1, $0.element, key: "a\($0.offset)") }
        return (FakeBackEnd(changes: FakeBackEnd.changes(tasks)), ids)
    }

    @Test func aNewTaskShowsOnTopAtOnceAndIsSent() async throws {
        let (backEnd, ids) = Self.inbox(1)
        let (store, _) = try Self.store(backEnd)
        await store.sync()

        store.add(name: "  Milk ")
        #expect(store.inbox.map(\.name) == ["Milk", "Task 1"])
        #expect(store.inbox.last?.id == ids[0])
        await store.sync()
        #expect(backEnd.commands.map(\.changes) == [TaskChange(name: "Milk", list: .inbox)])
    }

    @Test func undoingTheClosePutsTheTaskOnTopOfTheInbox() async throws {
        let (backEnd, ids) = Self.inbox(2)
        let (store, _) = try Self.store(backEnd)
        await store.sync()

        store.close(store.inbox[1])
        #expect(store.inbox.map(\.id) == [ids[0]])
        #expect(store.closed.map(\.id) == [ids[1]])
        #expect(store.undoable?.task.id == ids[1])
        store.undo()
        #expect(store.inbox.map(\.id) == [ids[1], ids[0]])
        #expect(store.undoable == nil)
        await store.sync()
        #expect(backEnd.commands.map(\.changes) == [TaskChange(list: .closed), TaskChange(list: .inbox)])
    }

    @Test func aTaskPutOffForLaterGoesOnTopOfItAndComesBackToItsPlaceOnUndo() async throws {
        let (backEnd, ids) = Self.inbox(3)
        let (store, _) = try Self.store(backEnd)
        await store.sync()

        store.move(store.inbox[1], to: .later)
        #expect(store.inbox.map(\.id) == [ids[0], ids[2]])
        #expect(store.later.map(\.id) == [ids[1]])
        store.undo()
        #expect(store.inbox.map(\.id) == ids)
        await store.sync()
        // On top the back end finds the key itself
        #expect(backEnd.commands.first?.changes == TaskChange(list: .later))
        #expect(backEnd.commands.last?.changes.list == .inbox)
        #expect(backEnd.commands.last?.changes.orderKey.map { OrderKeys.less("a0", $0) && OrderKeys.less($0, "a2") } == true)
    }

    @Test(arguments: [(0, 3, 2), (2, 0, 0), (1, 3, 2), (2, 1, 1)])
    func aMovedTaskGetsAKeyBetweenItsNewNeighbours(from: Int, destination: Int, expected: Int) async throws {
        let (backEnd, _) = Self.inbox(3)
        let (store, _) = try Self.store(backEnd)
        await store.sync()
        let moved = store.inbox[from]

        store.move(.inbox, from: [from], to: destination)

        #expect(store.inbox[expected].id == moved.id)
        #expect(store.inbox.map(\.orderKey!) == store.inbox.map(\.orderKey!).sorted(by: OrderKeys.less))
        let key = store.inbox[expected].orderKey
        await store.sync()
        #expect(backEnd.commands.map(\.changes.orderKey) == [key])
    }

    @Test func aTaskMovedBetweenTasksWithEqualKeysGoesAfterThem() async throws {
        let ids = [UUID(), UUID(), UUID()]
        let backEnd = FakeBackEnd(changes: FakeBackEnd.changes([
            FakeBackEnd.task(1, ids[0], key: "a0"), FakeBackEnd.task(2, ids[1], key: "a0"), FakeBackEnd.task(3, ids[2], key: "a5"),
        ]))
        let (store, _) = try Self.store(backEnd)
        await store.sync()

        store.move(.inbox, from: [2], to: 1)

        let key = try #require(store.task(ids[2])?.orderKey)
        #expect(OrderKeys.less("a0", key) && OrderKeys.less(key, "a5"))
    }

    @Test func aChangeMadeOfflineIsKeptAndSentLater() async throws {
        let (backEnd, ids) = Self.inbox(2)
        let (store, local) = try Self.store(backEnd)
        await store.sync()

        backEnd.status = 503
        store.close(store.inbox[0])
        await store.sync()
        #expect(store.error == nil)
        #expect(store.closed.map(\.id) == [ids[0]])
        #expect(local.hasPending)

        #expect(await store.pushPending() == false)
        backEnd.status = nil
        await store.sync()
        #expect(!local.hasPending)
        #expect(backEnd.commands.map(\.taskId) == [ids[0]])
    }

    @Test func aRejectedTokenLogsTheUserOutButKeepsTheChanges() async throws {
        var loggedOut = false
        let backEnd = FakeBackEnd()
        let (store, local) = try Self.store(backEnd, onUnauthorized: { loggedOut = true })
        backEnd.status = 401

        store.add(name: "Milk")
        await store.sync()

        #expect(loggedOut)
        #expect(store.error == nil)
        #expect(local.hasPending)
    }
}
