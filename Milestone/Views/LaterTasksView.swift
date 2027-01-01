import SwiftUI

/// The open tasks that are not needed any time soon.
struct LaterTasksView: View {
    let store: TaskStore
    @State private var selected: TaskItem?

    var body: some View {
        List {
            Section {
                ForEach(store.later.tasks) { task in
                    TaskRow(task: task) { Task { await store.close(task) } } open: { selected = task }
                        .swipeActions(edge: .leading) {
                            Button { Task { await store.close(task) } } label: { Label("Done", systemImage: "checkmark") }
                                .tint(.green)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { Task { await store.delete(task) } } label: { Label("Delete", systemImage: "trash") }
                            Button { Task { await store.move(task, to: .inbox) } } label: { Label("To tasks", systemImage: "tray.and.arrow.up") }
                                .tint(.blue)
                        }
                        .onAppear { if task.id == store.later.tasks.last?.id { Task { await store.loadMore(.later) } } }
                        .card()
                }
                .onMove { source, destination in Task { await store.move(.later, from: source, to: destination) } }
            }

            Group {
                if store.loading.contains(.later) && store.later.hasMore {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if store.later.total > 0 {
                    Text("\(store.later.total) tasks")
                }
            }
            .cardListFooter()
        }
        .cardList()
        .overlay {
            if store.later.tasks.isEmpty && store.later.isFresh {
                ContentUnavailableView("Nothing for later", systemImage: "moon.zzz", description: Text("Swipe a task to the left to put it off"))
                    .allowsHitTesting(false)
            }
        }
        .refreshable { await store.refresh(.later) }
        .navigationTitle("Later")
        .sheet(item: $selected) { task in
            TaskDetailView(store: store, taskId: task.id)
        }
        .undoToast(store)
        .task { await store.refresh(.later) }
    }
}
