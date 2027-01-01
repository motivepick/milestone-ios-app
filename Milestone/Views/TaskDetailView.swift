import SwiftUI

struct TaskDetailView: View {
    let store: TaskStore
    let taskId: Int
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var confirmingDelete = false
    @State private var pickingDate = false
    @FocusState private var focused: Field?

    private enum Field { case name, description }

    private var task: TaskItem? { store.task(taskId) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Task", text: $name, axis: .vertical)
                        .font(.title3)
                        .focused($focused, equals: .name)
                        .onChange(of: name) { _, value in
                            // The name is a single line, Return finishes it
                            if value.contains("\n") {
                                name = value.replacing("\n", with: "")
                                focused = nil
                            }
                        }
                        .accessibilityIdentifier("taskName")
                    TextField("Additional details", text: $description, axis: .vertical)
                        .lineLimit(3...)
                        .focused($focused, equals: .description)
                        .accessibilityIdentifier("taskDescription")
                }

                Section("Due date") {
                    dueDateButtons
                    // The calendar takes most of the screen, so it opens only on demand
                    if pickingDate {
                        DatePicker("Due date", selection: pickedDate, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                    }
                }

                if let list = store.openList(of: taskId) {
                    Section {
                        Button {
                            guard let task else { return }
                            dismiss()
                            Task { await store.move(task, to: list == .inbox ? .later : .inbox) }
                        } label: {
                            if list == .inbox {
                                Label("Put off for later", systemImage: "moon.zzz")
                            } else {
                                Label("Move to tasks", systemImage: "tray.and.arrow.up")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                Section {
                    Button("Delete", role: .destructive) { confirmingDelete = true }
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Delete the task?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    guard let task else { return }
                    dismiss()
                    Task { await store.delete(task) }
                }
            }
        }
        .onAppear {
            name = task?.name ?? ""
            description = task?.description ?? ""
        }
        .onChange(of: focused) { old, _ in
            if old != nil { saveText() }
        }
        .onDisappear(perform: saveText)
        .presentationDragIndicator(.visible)
    }

    private var dueDateButtons: some View {
        let now = Date.now
        let options: [(LocalizedStringKey, Date)] = [
            ("Today", DueDates.today(now: now)),
            ("Tomorrow", DueDates.tomorrow(now: now)),
            ("Next week", DueDates.nextWeek(now: now)),
        ]
        let dueDate = task?.dueDate
        let isQuickDate = options.contains { isSameDay(dueDate, $0.1) }
        return FlowLayout(spacing: 8) {
            ForEach(options.indices, id: \.self) { index in
                let (title, date) = options[index]
                chip(Text(title), isSelected: isSameDay(dueDate, date)) {
                    pickingDate = false
                    setDueDate(date)
                }
            }
            if let dueDate, !isQuickDate {
                chip(Text(dueDate, format: .dateTime.day().month().year(yearIfOtherThanCurrent(dueDate))), isSelected: true) {
                    withAnimation { pickingDate.toggle() }
                }
            } else {
                chip(Text("Pick a date"), isSelected: false) {
                    withAnimation { pickingDate.toggle() }
                }
            }
            chip(Text("No date"), isSelected: dueDate == nil) {
                pickingDate = false
                setDueDate(nil)
            }
        }
        .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
    }

    private func yearIfOtherThanCurrent(_ date: Date) -> Date.FormatStyle.Symbol.Year {
        let calendar = DueDates.calendar()
        return calendar.component(.year, from: date) == calendar.component(.year, from: .now) ? .omitted : .defaultDigits
    }

    private func chip(_ title: Text, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        }
        .buttonStyle(.plain)
    }

    private var pickedDate: Binding<Date> {
        Binding(
            get: { task?.dueDate ?? .now },
            set: { setDueDate(DueDates.endOfDay($0)) }
        )
    }

    private func isSameDay(_ a: Date?, _ b: Date?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): DueDates.calendar().isDate(a, inSameDayAs: b)
        default: false
        }
    }

    private func setDueDate(_ date: Date?) {
        guard let task, !isSameDay(task.dueDate, date) else { return }
        let changes = date.map { UpdateTaskRequest(dueDate: $0) } ?? UpdateTaskRequest(deleteDueDate: true)
        Task { await store.update(task, changes) }
    }

    private func saveText() {
        guard let task else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var changes = UpdateTaskRequest()
        if !trimmed.isEmpty && trimmed != task.name { changes.name = trimmed }
        if description != (task.description ?? "") { changes.description = description }
        guard changes != UpdateTaskRequest() else { return }
        Task { await store.update(task, changes) }
    }
}

/// Puts the views in rows, moving to the next row when one is full.
private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(subviews, width: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var origin = CGPoint.zero
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if origin.x > 0 && origin.x + size.width > width {
                origin = CGPoint(x: 0, y: origin.y + rowHeight + spacing)
                rowHeight = 0
            }
            frames.append(CGRect(origin: origin, size: size))
            origin.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return frames
    }
}
