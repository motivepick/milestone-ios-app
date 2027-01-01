import SwiftUI

struct InboxView: View {
    let auth: AuthStore
    @Binding var deepLink: DeepLink?
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: TaskStore
    @State private var newTask = ""
    @State private var selected: TaskItem?
    @State private var user: User?
    @State private var isAdding = false

    init(auth: AuthStore, deepLink: Binding<DeepLink?>) {
        self.auth = auth
        _deepLink = deepLink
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
                                Button { Task { await store.move(task, to: .later) } } label: { Label("Later", systemImage: "moon.zzz") }
                                    .tint(.indigo)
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
            .undoToast(store)
            .alert("Could not save the change", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.error ?? "")
            }
        }
        .task { await store.refresh(.inbox) }
        .task { user = try? await auth.api.user() }
        // The tasks may have changed in the widget or on the web meanwhile
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refresh(.inbox) } }
        }
        .onChange(of: deepLink, initial: true) { _, link in open(link) }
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
                    LaterTasksView(store: store)
                } label: {
                    Label("Later", systemImage: "moon.zzz")
                }
                NavigationLink {
                    ClosedTasksView(store: store)
                } label: {
                    Label("Closed", systemImage: "checkmark.circle")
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

    private func open(_ link: DeepLink?) {
        guard let link else { return }
        deepLink = nil
        switch link {
        case .newTask:
            selected = nil
            isAdding = true
        case .task(let id):
            isAdding = false
            selected = store.task(id)
        }
    }

    private func close(_ task: TaskItem) {
        Task { await store.close(task) }
    }
}
