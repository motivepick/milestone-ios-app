import SwiftUI

struct ClosedTasksView: View {
    let store: TaskStore
    @State private var selected: TaskItem?

    var body: some View {
        List {
            Section {
                ForEach(store.closed.tasks) { task in
                    TaskRow(task: task) { Task { await store.reopen(task) } } open: { selected = task }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { Task { await store.delete(task) } } label: { Label("Delete", systemImage: "trash") }
                        }
                        .onAppear { if task.id == store.closed.tasks.last?.id { Task { await store.loadMore(.closed) } } }
                }
            } footer: {
                if store.loading.contains(.closed) {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if store.closed.total > 0 {
                    Text("\(store.closed.total) tasks")
                }
            }
        }
        .listRowSpacing(8)
        .listSectionSpacing(.compact)
        .overlay {
            if store.closed.tasks.isEmpty && store.closed.isFresh {
                ContentUnavailableView("No tasks!", systemImage: "tray")
            }
        }
        .refreshable { await store.refresh(.closed) }
        .navigationTitle("Closed")
        .sheet(item: $selected) { task in
            TaskDetailView(store: store, taskId: task.id)
        }
        .task { await store.refresh(.closed) }
    }
}
