import SwiftUI

struct TaskRow: View {
    let task: TaskItem
    let toggle: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: toggle) {
                Image(systemName: task.closed ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(task.closed ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(task.isDraft)
            .accessibilityLabel(task.closed ? Text("Reopen") : Text("Done"))

            VStack(alignment: .leading, spacing: 2) {
                Text(task.name)
                    .strikethrough(task.closed)
                    .foregroundStyle(task.closed ? .secondary : .primary)
                if let dueDate = task.dueDate {
                    DueDateLabel(date: dueDate, dimmed: task.closed)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .opacity(task.isDraft ? 0.5 : 1)
        .contentShape(Rectangle())
    }
}

struct DueDateLabel: View {
    let date: Date
    /// A closed task is neither overdue nor due today
    var dimmed = false

    var body: some View {
        // Redrawn after midnight, so "tomorrow" becomes "today"
        TimelineView(.everyMinute) { context in
            let tone = dimmed ? .normal : DueDates.tone(of: date, now: context.date)
            Label(DueDates.label(of: date, now: context.date), systemImage: "calendar")
                .labelStyle(.titleAndIcon)
                .font(.footnote)
                .foregroundStyle(tone == .overdue ? AnyShapeStyle(.red) : tone == .today ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        }
    }
}
