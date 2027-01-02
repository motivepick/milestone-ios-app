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
    @State private var confirmingLogOut = false
    @State private var query = ""
    @State private var searchIndex = TaskSearch.Index()

    init(auth: AuthStore, deepLink: Binding<DeepLink?>) {
        self.auth = auth
        _deepLink = deepLink
        _store = State(initialValue: TaskStore(api: auth.api, onUnauthorized: { [weak auth] in auth?.forget() }))
    }

    var body: some View {
        // Once for the results and for the empty state
        let searchWords = TaskSearch.words(query)
        let searchGroups = searchIndex.search(inbox: store.inbox, later: store.later, closed: store.closed, query: query)
        NavigationStack {
            List {
                if searchWords.isEmpty {
                    // The plus stands where the tasks have their circles, so the text starts in line with theirs
                    HStack(alignment: .top, spacing: 12) {
                        // In line with the first line of a long new task
                        Image(systemName: "plus")
                            .font(.title2)
                            .foregroundStyle(.tint)
                            .frame(width: TaskRow.markWidth, height: NewTaskField.lineHeight)
                            .accessibilityHidden(true)
                            .onTapGesture { isAdding = true }
                        NewTaskField(placeholder: String(localized: "What should I not forget?"), text: $newTask, isFocused: $isAdding, onReturn: add)
                    }
                        .stableListReordering()
                        .card()

                    Section {
                        ForEach(store.inbox) { task in
                            TaskRow(task: task) { close(task) } open: {
                                isAdding = false
                                selected = task
                            }
                                .swipeActions(edge: .leading) {
                                    Button { close(task) } label: { Label("Done", systemImage: "checkmark") }
                                        .tint(.green)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { store.delete(task) } label: { Label("Delete", systemImage: "trash") }
                                    Button { store.move(task, to: .later) } label: { Label("Later", systemImage: "moon.zzz") }
                                        .tint(.indigo)
                                }
                                .card()
                        }
                        .onMove { source, destination in store.move(.inbox, from: source, to: destination) }
                    }

                    footer
                        .cardListFooter()
                } else {
                    SearchResults(store: store, groups: searchGroups, words: searchWords) { task in selected = task }
                }
            }
            .cardList()
            .scrollDismissesKeyboard(.immediately)
            .overlay { emptyState(searching: !searchWords.isEmpty, found: !searchGroups.isEmpty) }
            .searchable(text: $query, prompt: Text("Find a task"))
            .refreshable { await store.sync() }
            .navigationTitle("Tasks")
            .toolbar { menu }
            .sheet(item: $selected) { task in
                TaskDetailView(store: store, taskId: task.id)
            }
            .undoToast(store)
            .alert("Some changes are not sent yet", isPresented: $confirmingLogOut) {
                Button("Log out", role: .destructive) { Task { await logOut() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("They will be lost if you log out now. Connect to the internet to send them.")
            }
            .alert("Could not save the change", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.error ?? "")
            }
        }
        .task { user = try? await auth.api.user() }
        // While the app is open, the changes made on the web or in the widget show by themselves
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            store.reload()
            store.requestSync()
            await store.listen()
        }
        .onChange(of: deepLink, initial: true) { _, link in open(link) }
    }

    @ViewBuilder private var footer: some View {
        if !store.inbox.isEmpty {
            Text("\(store.inbox.count) tasks")
        }
    }

    @ViewBuilder private func emptyState(searching: Bool, found: Bool) -> some View {
        if searching {
            if !found {
                ContentUnavailableView.search(text: query)
            }
        } else if store.inbox.isEmpty && store.isLoaded {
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
                        // The tasks of a temporary user are deleted anyway
                        if await store.pushPending() || user?.temporary == true {
                            await logOut()
                        } else {
                            confirmingLogOut = true
                        }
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

    private func logOut() async {
        store.clear()
        await auth.logOut()
    }

    /// Return adds the task and keeps the keyboard for the next one, on an empty field it hides the keyboard
    private func add() {
        let name = newTask.trimmingCharacters(in: .whitespaces)
        newTask = ""
        if name.isEmpty {
            isAdding = false
        } else {
            store.add(name: name)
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
        store.close(task)
    }
}
