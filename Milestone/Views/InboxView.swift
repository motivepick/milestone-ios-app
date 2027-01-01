import SwiftUI

struct InboxView: View {
    let auth: AuthStore
    @State private var store: TaskStore
    @State private var newTask = ""
    @State private var selected: TaskItem?
    @State private var user: User?
    @State private var isAdding = false

    init(auth: AuthStore) {
        self.auth = auth
        _store = State(initialValue: TaskStore(api: auth.api, onUnauthorized: { [weak auth] in auth?.forget() }))
    }

    var body: some View {
        NavigationStack {
            List {
                // The plus stands where the tasks have their circles, so the text starts in line with theirs
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .frame(width: TaskRow.markWidth)
                        .accessibilityHidden(true)
                        .onTapGesture { isAdding = true }
                    NewTaskField(placeholder: String(localized: "What should I not forget?"), text: $newTask, isFocused: $isAdding, onReturn: add)
                }
                    .stableListReordering()
                    .card()

                Section {
                    ForEach(store.inbox.tasks) { task in
                        TaskRow(task: task) { close(task) } open: {
                            isAdding = false
                            selected = task
                        }
                            .swipeActions(edge: .leading) {
                                Button { close(task) } label: { Label("Done", systemImage: "checkmark") }
                                    .tint(.green)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { Task { await store.delete(task) } } label: { Label("Delete", systemImage: "trash") }
                            }
                            .onAppear { if task.id == store.inbox.tasks.last?.id { Task { await store.loadMore(.inbox) } } }
                            .card()
                    }
                    .onMove { source, destination in Task { await store.move(.inbox, from: source, to: destination) } }
                }

                footer
                    .cardListFooter()
            }
            .cardList()
            .scrollDismissesKeyboard(.immediately)
            .overlay { emptyState }
            .refreshable { await store.refresh(.inbox) }
            .navigationTitle("Tasks")
            .toolbar { menu }
            .sheet(item: $selected) { task in
                TaskDetailView(store: store, taskId: task.id)
            }
            .safeAreaInset(edge: .bottom) { undoToast }
            .animation(.default, value: store.justClosed)
            .sensoryFeedback(.success, trigger: store.justClosed) { _, closed in closed != nil }
            .alert("Could not save the change", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.error ?? "")
            }
        }
        .task { await store.refresh(.inbox) }
        .task { user = try? await auth.api.user() }
    }

    @ViewBuilder private var footer: some View {
        if store.loading.contains(.inbox) && store.inbox.hasMore {
            HStack { Spacer(); ProgressView(); Spacer() }
        } else if store.inbox.total > 0 {
            Text("\(store.inbox.total) tasks")
        }
    }

    @ViewBuilder private var emptyState: some View {
        if store.inbox.tasks.isEmpty && store.inbox.isFresh {
            ContentUnavailableView("No tasks!", systemImage: "checkmark.circle")
                .allowsHitTesting(false)
        }
    }

    private var menu: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                NavigationLink {
                    ClosedTasksView(store: store)
                } label: {
                    Label("Show closed", systemImage: "checkmark.circle")
                }
                Button(role: user?.temporary == true ? .destructive : nil) {
                    Task {
                        store.clear()
                        await auth.logOut()
                    }
                } label: {
                    if user?.temporary == true {
                        Label("Delete tasks and log out", systemImage: "rectangle.portrait.and.arrow.right")
                    } else {
                        Label("Log out", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityIdentifier("menu")
        }
    }

    @ViewBuilder private var undoToast: some View {
        if let closed = store.justClosed {
            HStack {
                Text("Task completed")
                    .lineLimit(1)
                Spacer()
                Button("Undo") { Task { await store.undoClosing() } }
                    .bold()
            }
            .padding()
            .background(.regularMaterial, in: .rect(cornerRadius: 14))
            .padding(.horizontal)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: closed.id) {
                try? await Task.sleep(for: .seconds(5))
                if !Task.isCancelled { withAnimation { store.dismissUndo() } }
            }
        }
    }

    /// Return adds the task and keeps the keyboard for the next one, on an empty field it hides the keyboard
    private func add() {
        let name = newTask.trimmingCharacters(in: .whitespaces)
        newTask = ""
        if name.isEmpty {
            isAdding = false
        } else {
            Task { await store.add(name: name) }
        }
    }

    private func close(_ task: TaskItem) {
        Task { await store.close(task) }
    }
}
