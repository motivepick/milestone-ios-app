import SwiftUI

struct TaskRow: View {
    let task: TaskItem
    let toggle: () -> Void
    let open: () -> Void
    /// The words of the search to highlight, none outside of it
    var highlight: [TaskSearch.Text] = []

    /// The width of the circle, so that the marks of other rows take the same place
    static let markWidth: CGFloat = 26

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: toggle) {
                Image(systemName: task.closed ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(task.closed ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: Self.markWidth)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(task.closed ? Text("Reopen") : Text("Done"))

            // A regular button highlights the whole row on tap, the borderless one above keeps its own taps.
            // It tints its content, so the colors below are concrete instead of hierarchical.
            Button(action: open) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(highlighted(task.name))
                        .strikethrough(task.closed)
                        .foregroundStyle(task.closed ? Color.secondary : Color.primary)
                    if task.dueDate != nil || note != nil {
                        HStack(spacing: 10) {
                            if let dueDate = task.dueDate {
                                DueDateLabel(date: dueDate, dimmed: task.closed)
                                    .layoutPriority(1)
                            }
                            if let note {
                                Label { Text(highlighted(note)) } icon: { Image(systemName: "note.text") }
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
            .accessibilityIdentifier("openTask")
        }
    }

    private var note: String? {
        if !highlight.isEmpty, let snippet = TaskSearch.snippet(name: task.name, description: task.description, words: highlight) {
            return snippet
        }
        let firstLine = task.description
            .split(whereSeparator: \.isNewline)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return firstLine.map { String($0).trimmingCharacters(in: .whitespaces) }
    }

    private func highlighted(_ text: String) -> AttributedString {
        var attributed = AttributedString(text)
        guard !highlight.isEmpty else { return attributed }
        for range in TaskSearch.ranges(of: highlight, in: text) {
            let start = String.Index(utf16Offset: range.lowerBound, in: text)
            let end = String.Index(utf16Offset: range.upperBound, in: text)
            guard let from = AttributedString.Index(start, within: attributed),
                  let to = AttributedString.Index(end, within: attributed) else { continue }
            attributed[from..<to].backgroundColor = .searchMatch
            attributed[from..<to].foregroundColor = .primary
        }
        return attributed
    }
}

extension Color {
    /// Like the found text in Safari and Notes, denser in the dark so that the match stays readable
    static let searchMatch = Color(uiColor: UIColor { traits in
        UIColor.systemYellow.withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.5 : 0.4)
    })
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

/// Cards in a plain list: the inset grouped style changes the width of a row while it is dragged,
/// the text wraps anew and the neighbors jump, so the card is drawn as the row background instead.
nonisolated enum Card {
    static let margin: CGFloat = 16
    static let gap: CGFloat = 8
    static let padding = EdgeInsets(top: 11, leading: 20, bottom: 11, trailing: 20)
}

extension View {
    func card() -> some View {
        listRowInsets(EdgeInsets(
            top: Card.gap / 2 + Card.padding.top,
            leading: Card.margin + Card.padding.leading,
            bottom: Card.gap / 2 + Card.padding.bottom,
            trailing: Card.margin + Card.padding.trailing
        ))
        .listRowSeparator(.hidden)
        .contentShape(.dragPreview, CardShape())
        .listRowBackground(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
                .padding(.horizontal, Card.margin)
                .padding(.vertical, Card.gap / 2)
        )
    }

    /// A row under the cards, like a section footer, but not sticky as the footers of a plain list
    func cardListFooter() -> some View {
        font(.footnote)
            .foregroundStyle(.secondary)
            .listRowInsets(EdgeInsets(top: 4, leading: Card.margin + Card.padding.leading, bottom: 8, trailing: Card.margin))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    func cardList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color(.systemGroupedBackground))
    }
}

/// The card around the row content, so that a lifted row looks like the card and not like a full-width strip.
private nonisolated struct CardShape: Shape {
    func path(in rect: CGRect) -> Path {
        let card = rect.insetBy(dx: -Card.padding.leading, dy: -Card.padding.top)
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous).path(in: card)
        // Handed over as a rounded rectangle, the preview gets the corners of UIKit, rounder than the card on a short row
        return Path(shape.cgPath.mutableCopy()!)
    }
}
