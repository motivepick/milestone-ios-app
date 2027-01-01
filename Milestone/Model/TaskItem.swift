import Foundation

/// Named so, since `Task` is taken by Swift concurrency.
nonisolated struct TaskItem: Codable, Identifiable, Hashable, Sendable {
    let id: Int
    var name: String
    var description: String?
    var dueDate: Date?
    var closed: Bool
}

nonisolated enum TaskListType: String, Codable, Sendable {
    case inbox = "INBOX"
    case closed = "CLOSED"
}

nonisolated struct TaskPage: Decodable, Sendable {
    struct Page: Decodable, Sendable {
        let totalElements: Int
    }

    let content: [TaskItem]
    let page: Page
}

nonisolated struct User: Decodable, Sendable {
    let accountId: String
    let name: String
    let temporary: Bool
}

nonisolated struct CreateTaskRequest: Encodable, Sendable {
    let name: String
    let dueDate: Date?
}

/// Only the set fields are changed, `deleteDueDate` is needed since a missing `dueDate` means "keep it".
nonisolated struct UpdateTaskRequest: Encodable, Sendable, Equatable {
    var name: String?
    var description: String?
    var dueDate: Date?
    var deleteDueDate: Bool?
}

nonisolated struct TaskPositionChange: Encodable, Sendable {
    let sourceListId: String
    let taskId: Int
    let destinationListId: String
    let destinationIndex: Int
}
