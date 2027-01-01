import SwiftUI

/// The open tasks that are not needed any time soon.
struct LaterTasksView: View {
    let store: TaskStore
    @State private var selected: TaskItem?

    var body: some View {
        List {
            Section {
                ForEach(store.later) { task in
                    TaskRow(task: task) { store.close(task) } open: { selected = task }
                        .swipeActions(edge: .leading) {
                            Button { store.close(task) } label: { Label("Done", systemImage: "checkmark") }
                                .tint(.green)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { store.delete(task) } label: { Label("Delete", systemImage: "trash") }
                            Button { store.move(task, to: .inbox) } label: { Label("To tasks", systemImage: "tray.and.arrow.up") }
                                .tint(.blue)
                        }
                        .card()
                }
                .onMove { source, destination in store.move(.later, from: source, to: destination) }
            }

            Group {
                if !store.later.isEmpty {
                    Text("\(store.later.count) tasks")
                }
            }
            .cardListFooter()
        }
        .cardList()
        .overlay {
            if store.later.isEmpty && store.isLoaded {
                ContentUnavailableView("Nothing for later", systemImage: "moon.zzz", description: Text("Swipe a task to the left to put it off"))
                    .allowsHitTesting(false)
            }
        }
        .refreshable { await store.sync() }
        .navigationTitle("Later")
        .sheet(item: $selected) { task in
            TaskDetailView(store: store, taskId: task.id)
        }
        .undoToast(store)
    }
}
