import SwiftUI

struct ClosedTasksView: View {
    let store: TaskStore
    @State private var selected: TaskItem?

    var body: some View {
        List {
            ForEach(ClosingDays.group(store.closed.tasks)) { day in
                Section {
                    ForEach(day.tasks) { task in
                        TaskRow(task: task) { Task { await store.reopen(task) } } open: { selected = task }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { Task { await store.delete(task) } } label: { Label("Delete", systemImage: "trash") }
                            }
                            .onAppear { if task.id == store.closed.tasks.last?.id { Task { await store.loadMore(.closed) } } }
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
                if store.loading.contains(.closed) {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if store.closed.total > 0 {
                    Text("\(store.closed.total) tasks")
                }
            }
            .cardListFooter()
        }
        .cardList()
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
