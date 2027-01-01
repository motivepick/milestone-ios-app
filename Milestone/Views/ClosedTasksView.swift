import SwiftUI

struct ClosedTasksView: View {
    let store: TaskStore
    @State private var selected: TaskItem?

    var body: some View {
        List {
            ForEach(ClosingDays.group(store.closed)) { day in
                Section {
                    ForEach(day.tasks) { task in
                        TaskRow(task: task) { store.reopen(task) } open: { selected = task }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { store.delete(task) } label: { Label("Delete", systemImage: "trash") }
                            }
                            .card()
                    }
                } header: {
                    Group {
                        if let start = day.start { Text(ClosingDays.title(of: start)) } else { Text("Earlier") }
                    }
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .textCase(nil)
                    .padding(.leading, Card.padding.leading)
                }
            }

            Group {
                if !store.closed.isEmpty {
                    Text("\(store.closed.count) tasks")
                }
            }
            .cardListFooter()
        }
        .cardList()
        .overlay {
            if store.closed.isEmpty && store.isLoaded {
                ContentUnavailableView("No tasks!", systemImage: "tray")
            }
        }
        .refreshable { await store.sync() }
        .navigationTitle("Closed")
        .sheet(item: $selected) { task in
            TaskDetailView(store: store, taskId: task.id)
        }
    }
}
