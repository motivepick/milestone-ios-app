import SwiftUI

struct TaskRow: View {
    let task: TaskItem
    let toggle: () -> Void
    let open: () -> Void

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

            // A regular button highlights the whole row on tap, the borderless one above keeps its own taps.
            // It tints its content, so the colors below are concrete instead of hierarchical.
            Button(action: open) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.name)
                        .strikethrough(task.closed)
                        .foregroundStyle(task.closed ? Color.secondary : Color.primary)
                    if task.dueDate != nil || note != nil {
                        HStack(spacing: 10) {
                            if let dueDate = task.dueDate {
                                DueDateLabel(date: dueDate, dimmed: task.closed)
                                    .layoutPriority(1)
                            }
                            if let note {
                                Label(note, systemImage: "note.text")
                                    .labelStyle(.compact)
                                    .font(.footnote)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .disabled(task.isDraft)
            .accessibilityIdentifier("openTask")
        }
        .opacity(task.isDraft ? 0.5 : 1)
    }

    private var note: String? {
        let firstLine = task.description?
            .split(whereSeparator: \.isNewline)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return firstLine.map { String($0).trimmingCharacters(in: .whitespaces) }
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
                .labelStyle(.compact)
                .font(.footnote)
                .foregroundStyle(tone == .overdue ? AnyShapeStyle(.red) : tone == .today ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary))
                .lineLimit(1)
        }
    }
}

/// The standard label leaves a wide gap between a small icon and its title
struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

extension LabelStyle where Self == CompactLabelStyle {
    static var compact: CompactLabelStyle { CompactLabelStyle() }
}
