import Foundation
import Testing
@testable import Milestone

struct SharedWithWidgetTests {
    @Test func theWidgetShowsTheOpenTasksOfTheInboxInTheirOrder() {
        let tasks = [
            TaskItem(id: UUID(), name: "b", orderKey: "a1"),
            TaskItem(id: UUID(), name: "later", list: .later, orderKey: "a0"),
            TaskItem(id: UUID(), name: "a", orderKey: "a0"),
            TaskItem(id: UUID(), name: "closed", closed: true, list: .closed, orderKey: "Zz"),
        ]
        #expect(Inbox(all: tasks).tasks.map(\.name) == ["a", "b"])
    }

    @Test(arguments: [
        ("milestone://new-task", DeepLink.newTask),
        ("milestone://task/1C4B0B8E-4D21-4C57-9B0E-2F8D4B1E6A11", DeepLink.task(UUID(uuidString: "1C4B0B8E-4D21-4C57-9B0E-2F8D4B1E6A11")!)),
        ("milestone://task/42", nil),
        ("milestone://task/abc", nil),
        ("milestone://something", nil),
        ("motive://login?token=x", nil),
    ])
    func theLinksFromTheWidgetOpenTheApp(url: String, link: DeepLink?) {
        #expect(DeepLink(URL(string: url)!) == link)
    }

    @Test func aLinkLeadsBackToItself() {
        #expect(DeepLink(DeepLink.newTask.url) == .newTask)
        let id = UUID()
        #expect(DeepLink(DeepLink.task(id).url) == .task(id))
    }
}
