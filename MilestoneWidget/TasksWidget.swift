import AppIntents
import SwiftUI
import WidgetKit

struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedWithWidget.tasksWidgetKind, provider: TasksProvider()) { entry in
            TasksWidgetView(entry: entry)
        }
        .configurationDisplayName("Tasks")
        .description("The first tasks of the list. Close them right here.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct TasksWidgetView: View {
    let entry: TasksEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryRectangular {
                lockScreen
            } else if let inbox = entry.inbox {
                tasks(inbox)
            } else {
                Text("Log in to Milestone")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .containerBackground(.background, for: .widget)
        // A small widget is a single tap target, so it is for writing a task down, the bigger ones open the list
        .widgetURL(family == .systemSmall ? DeepLink.newTask.url : nil)
    }

    private var rows: Int {
        switch family {
        case .systemLarge: 9
        case .systemMedium: 4
        default: 3
        }
    }

    private func tasks(_ inbox: Inbox) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Tasks")
                    .font(.headline)
                if !inbox.tasks.isEmpty {
                    Text(inbox.tasks.count, format: .number)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if family != .systemSmall {
                    Link(destination: DeepLink.newTask.url) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                    }
                    .accessibilityLabel(Text("New task"))
                }
            }

            if inbox.tasks.isEmpty {
                Spacer()
                Text("No tasks!")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ForEach(inbox.tasks.prefix(rows), id: \.id) { task in
                    row(task)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func row(_ task: TaskItem) -> some View {
        HStack(spacing: 8) {
            Button(intent: CloseTaskIntent(id: task.id.uuidString)) {
                Image(systemName: "circle")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Close the task"))

            Link(destination: DeepLink.task(task.id).url) {
                HStack(spacing: 6) {
                    Text(task.name)
                        .font(.subheadline)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let dueDate = task.dueDate {
                        dueDateLabel(dueDate)
                    }
                }
            }
        }
        .invalidatableContent()
    }

    /// Only the icon in a small widget, there is no room for the date next to the name
    @ViewBuilder private func dueDateLabel(_ date: Date) -> some View {
        let tone = DueDates.tone(of: date, now: entry.date)
        let style: AnyShapeStyle = tone == .overdue ? AnyShapeStyle(.red) : tone == .today ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)
        Group {
            if family == .systemSmall {
                Image(systemName: "calendar")
            } else {
                Text(DueDates.label(of: date, now: entry.date))
            }
        }
        .font(.caption)
        .foregroundStyle(style)
        .lineLimit(1)
    }

    private var lockScreen: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let inbox = entry.inbox {
                if inbox.tasks.isEmpty {
                    Text("No tasks!")
                } else {
                    ForEach(inbox.tasks.prefix(3), id: \.id) { task in
                        Text(task.name).lineLimit(1)
                    }
                }
            } else {
                Text("Log in to Milestone")
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Writes a task down from the Lock Screen
struct NewTaskWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NewTask", provider: NewTaskProvider()) { _ in
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
            }
            .accessibilityLabel(Text("New task"))
            .containerBackground(.background, for: .widget)
            .widgetURL(DeepLink.newTask.url)
        }
        .configurationDisplayName("New task")
        .description("Opens Milestone ready to write a task down.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct NewTaskProvider: TimelineProvider {
    struct Entry: TimelineEntry { let date: Date }

    func placeholder(in context: Context) -> Entry { Entry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now)], policy: .never))
    }
}
