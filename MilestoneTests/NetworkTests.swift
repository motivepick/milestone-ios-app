import Foundation
import Testing
@testable import Milestone

struct APIClientTests {
    @Test func theTokenIsTakenFromTheQueryOfTheCallback() {
        #expect(APIClient.token(from: URL(string: "motive://login?token=aB.c-D_e")!) == "aB.c-D_e")
        #expect(APIClient.token(from: URL(string: "motive://login?token=")!) == nil)
        #expect(APIClient.token(from: URL(string: "https://example.com/login?token=abc")!) == nil)
    }

    @Test func theTokenIsSentInTheCookieTheBackEndReads() async throws {
        let (api, requests) = StubProtocol.api { _ in (200, [:], #"{"accountId":"1","name":"","temporary":true}"#) }
        _ = try await api.user()
        #expect(requests().first?.value(forHTTPHeaderField: "Cookie") == "Authorization=Bearer%20token")
    }

    @Test func theTemporaryLoginReadsTheTokenFromTheRedirect() async throws {
        let (api, requests) = StubProtocol.api { _ in (302, ["Location": "motive://login?token=AbC"], "") }
        #expect(try await api.logInTemporarily() == "AbC")
        #expect(requests().first?.url?.query() == "mobile")
    }

    @Test func aRejectedTokenIsReported() async {
        let (api, _) = StubProtocol.api { _ in (401, [:], "") }
        await #expect(throws: APIError.unauthorized) { try await api.user() }
    }
}

struct TaskStoreTests {
    private nonisolated static func page(_ ids: [Int], total: Int? = nil) -> String {
        let tasks = ids.map { #"{"id":\#($0),"name":"Task \#($0)","description":"","dueDate":null,"closed":false}"# }
        return #"{"content":[\#(tasks.joined(separator: ","))],"page":{"size":40,"number":0,"totalElements":\#(total ?? ids.count),"totalPages":1}}"#
    }

    private static func store(_ handler: @escaping StubProtocol.Handler, onUnauthorized: @escaping () -> Void = {}) -> (TaskStore, () -> [URLRequest]) {
        let (api, requests) = StubProtocol.api(handler)
        return (TaskStore(api: api, cacheURL: nil, onUnauthorized: onUnauthorized), requests)
    }

    @Test func moreTasksAreLoadedFromWhereTheListEnds() async {
        let (store, requests) = Self.store { request in
            request.url!.query()!.contains("offset=0") ? (200, [:], Self.page([1, 2], total: 3)) : (200, [:], Self.page([2, 3], total: 3))
        }
        await store.refresh(.inbox)
        await store.loadMore(.inbox)
        #expect(store.inbox.tasks.map(\.id) == [1, 2, 3])
        #expect(!store.inbox.hasMore)
        #expect(requests().last?.url?.query()?.contains("offset=2") == true)
    }

    @Test func aNewTaskGetsTheIdFromTheBackEnd() async {
        let (store, requests) = Self.store { request in
            request.httpMethod == "POST"
                ? (200, [:], #"{"id":7,"name":"Milk","description":"","dueDate":null,"closed":false}"#)
                : (200, [:], Self.page([1]))
        }
        await store.refresh(.inbox)
        await store.add(name: "  Milk ")
        #expect(store.inbox.tasks.map(\.id) == [7, 1])
        #expect(store.inbox.total == 2)
        #expect(requests().last?.bodyString == #"{"name":"Milk"}"#)
    }

    @Test func aCloseThatFailsIsRolledBack() async {
        let (store, _) = Self.store { request in
            request.httpMethod == "PUT" ? (500, [:], "") : (200, [:], Self.page([1, 2, 3]))
        }
        await store.refresh(.inbox)
        await store.close(store.inbox.tasks[1])
        #expect(store.inbox.tasks.map(\.id) == [1, 2, 3])
        #expect(store.inbox.total == 3)
        #expect(store.closed.tasks.isEmpty)
        #expect(store.justClosed == nil)
        #expect(store.error != nil)
    }

    @Test func undoingTheClosePutsTheTaskOnTopOfTheInbox() async {
        let (store, requests) = Self.store { request in
            request.httpMethod == "PUT" ? (200, [:], "{}") : (200, [:], Self.page([1, 2]))
        }
        await store.refresh(.inbox)
        await store.close(store.inbox.tasks[1])
        #expect(store.justClosed?.id == 2)
        await store.undoClosing()
        #expect(store.inbox.tasks.map(\.id) == [2, 1])
        #expect(store.justClosed == nil)
        #expect(requests().map { $0.url!.path() }.suffix(2) == ["/api/tasks/2/closing", "/api/tasks/2/reopen"])
    }

    @Test(arguments: [(0, 3, 2), (2, 0, 0), (1, 3, 2)])
    func aMovedTaskIsSentWithItsFinalIndex(from: Int, destination: Int, expected: Int) async {
        let (store, requests) = Self.store { _ in (200, [:], Self.page([1, 2, 3])) }
        await store.refresh(.inbox)
        let moved = store.inbox.tasks[from]
        await store.move(.inbox, from: [from], to: destination)
        #expect(store.inbox.tasks[expected].id == moved.id)
        #expect(requests().last?.bodyString.contains(#""destinationIndex":\#(expected)"#) == true)
    }

    @Test func aRemovedDueDateIsSentExplicitly() async {
        let (store, requests) = Self.store { _ in (200, [:], #"{"content":[{"id":1,"name":"a","description":"","dueDate":"2027-01-02T02:15:59.644877Z","closed":false}],"page":{"totalElements":1}}"#) }
        await store.refresh(.inbox)
        await store.update(store.inbox.tasks[0], UpdateTaskRequest(deleteDueDate: true))
        #expect(store.inbox.tasks[0].dueDate == nil)
        #expect(requests().last?.bodyString == #"{"deleteDueDate":true}"#)
    }

    @Test func aRejectedTokenLogsTheUserOut() async {
        var loggedOut = false
        let (store, _) = Self.store({ _ in (401, [:], "") }, onUnauthorized: { loggedOut = true })
        await store.refresh(.inbox)
        #expect(loggedOut)
        #expect(store.error == nil)
    }
}
