import SwiftUI

/// The tasks found in all the lists, grouped by list. They are the usual rows, so a task can be closed, reopened, moved
/// or opened right there.
struct SearchResults: View {
    let store: TaskStore
    let groups: [TaskSearch.Group]
    let words: [TaskSearch.Text]
    let open: (TaskItem) -> Void

    var body: some View {
        ForEach(groups) { group in
            Section {
                ForEach(group.tasks) { task in
                    TaskRow(task: task, toggle: { toggle(task) }, open: { open(task) }, highlight: words)
                        .swipeActions(edge: .leading) {
                            if !task.closed {
                                Button { store.close(task) } label: { Label("Done", systemImage: "checkmark") }
                                    .tint(.green)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { store.delete(task) } label: { Label("Delete", systemImage: "trash") }
                            switch group.list {
                            case .inbox:
                                Button { store.move(task, to: .later) } label: { Label("Later", systemImage: "moon.zzz") }
                                    .tint(.indigo)
                            case .later:
                                Button { store.move(task, to: .inbox) } label: { Label("To tasks", systemImage: "tray.and.arrow.up") }
                                    .tint(.blue)
                            case .closed:
                                EmptyView()
                            }
                        }
                        .card()
                }
            } header: {
                Text(verbatim: "\(title(of: group.list)) · \(group.tasks.count)")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .textCase(nil)
                    .padding(.leading, Card.padding.leading)
            }
        }
    }

    private func title(of list: TaskListType) -> String {
        switch list {
        case .inbox: String(localized: "Tasks")
        case .later: String(localized: "Later")
        case .closed: String(localized: "Closed")
        }
    }

    private func toggle(_ task: TaskItem) {
        if task.closed { store.reopen(task) } else { store.close(task) }
    }
}
