import SwiftUI

extension View {
    /// Shows the last change the user may still undo at the bottom, for a few seconds.
    func undoToast(_ store: TaskStore) -> some View {
        safeAreaInset(edge: .bottom) { UndoToast(store: store) }
            .animation(.default, value: store.undoable)
            .sensoryFeedback(.success, trigger: store.undoable) { _, undoable in undoable?.kind == .closed }
    }
}

private struct UndoToast: View {
    let store: TaskStore

    var body: some View {
        if let undoable = store.undoable {
            HStack {
                Text(title(of: undoable.kind))
                    .lineLimit(1)
                Spacer()
                Button("Undo") { Task { await store.undo() } }
                    .bold()
            }
            .padding()
            .background(.regularMaterial, in: .rect(cornerRadius: 14))
            .padding(.horizontal)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: undoable) {
                try? await Task.sleep(for: .seconds(5))
                if !Task.isCancelled && store.undoable == undoable { withAnimation { store.dismissUndo() } }
            }
        }
    }

    private func title(of kind: TaskStore.Undoable.Kind) -> LocalizedStringKey {
        switch kind {
        case .closed: "Task completed"
        case .moved(_, _, to: .later): "Moved to later"
        case .moved: "Moved to tasks"
        }
    }
}
