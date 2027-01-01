import Foundation
import Testing
@testable import Milestone

struct SharedWithWidgetTests {
    private let tasks = [
        TaskItem(id: 1, name: "Buy milk", closed: false),
        TaskItem(id: 2, name: "Call the dentist", closed: false),
    ]

    @Test func theWidgetReadsTheTasksTheAppSaved() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try JSON.encoder.encode(TaskStore.List(tasks: tasks, total: 5, isFresh: true)).write(to: url)

        #expect(InboxSnapshot.read(from: url) == InboxSnapshot(tasks: tasks, total: 5))
    }

    @Test func theAppReadsTheTasksTheWidgetSaved() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try InboxSnapshot(tasks: tasks, total: 5).write(to: url)

        let list = try JSON.decoder.decode(TaskStore.List.self, from: Data(contentsOf: url))
        #expect(list.tasks == tasks && list.total == 5)
    }

    @Test func aClosedTaskLeavesTheSnapshot() {
        let snapshot = InboxSnapshot(tasks: tasks, total: 5)
        #expect(snapshot.removing(1) == InboxSnapshot(tasks: [tasks[1]], total: 4))
        #expect(snapshot.removing(42) == snapshot)
    }

    @Test(arguments: [
        ("milestone://new-task", DeepLink.newTask),
        ("milestone://task/42", DeepLink.task(42)),
        ("milestone://task/abc", nil),
        ("milestone://something", nil),
        ("motive://login?token=x", nil),
    ])
    func theLinksFromTheWidgetOpenTheApp(url: String, link: DeepLink?) {
        #expect(DeepLink(URL(string: url)!) == link)
    }

    @Test func aLinkLeadsBackToItself() {
        #expect(DeepLink(DeepLink.newTask.url) == .newTask)
        #expect(DeepLink(DeepLink.task(7).url) == .task(7))
    }
}
