import Foundation

/// Finds the tasks on the device as the user types, like the search of the web app
nonisolated enum TaskSearch {
    /// The texts of the tasks as they are compared, kept while the tasks do not change, so typing only looks them up
    final class Index {
        private struct Entry {
            let name: String
            let description: String
            let text: NSString
        }

        private var entries: [UUID: Entry] = [:]

        /// The tasks with all the words by list: the open ones, the later ones and the closed ones, each in its order
        func search(inbox: [TaskItem], later: [TaskItem], closed: [TaskItem], query: String) -> [Group] {
            let words = TaskSearch.words(query)
            guard !words.isEmpty else { return [] }
            let groups = [(TaskListType.inbox, inbox), (.later, later), (.closed, closed)]
                .map { list, tasks in Group(list: list, tasks: tasks.filter { matches($0, words) }) }
                .filter { !$0.tasks.isEmpty }
            // The deleted tasks are forgotten now and then
            if entries.count > 2 * (inbox.count + later.count + closed.count) { entries = [:] }
            return groups
        }

        private func matches(_ task: TaskItem, _ words: [Text]) -> Bool {
            let text = text(of: task)
            return words.allSatisfy { text.range(of: $0, options: .literal).location != NSNotFound }
        }

        private func text(of task: TaskItem) -> NSString {
            if let entry = entries[task.id], entry.name == task.name, entry.description == task.description {
                return entry.text
            }
            // The words have no spaces, so a word is not found across the two
            let text = normalize(task.name + "\n" + task.description) as NSString
            entries[task.id] = Entry(name: task.name, description: task.description, text: text)
            return text
        }
    }

    struct Group: Identifiable, Equatable {
        let list: TaskListType
        let tasks: [TaskItem]
        var id: TaskListType { list }
    }

    /// A text as it is compared
    typealias Text = String

    /// In lower case, with "ё" as "е". The work is left to Foundation, which is fast even in a debug build.
    static func normalize(_ text: String) -> Text {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
    }

    /// The words of the query, each must be found in the name or in the note, in any order
    static func words(_ query: String) -> [Text] {
        var seen = Set<Text>()
        return query.split(whereSeparator: \.isWhitespace)
            .map { normalize(String($0)) }
            .filter { seen.insert($0).inserted }
    }

    /// The UTF-16 offset of the word in the text from the given offset
    static func find(_ word: Text, in text: Text, from start: Int = 0) -> Int? {
        let text = text as NSString
        guard start < text.length else { return nil }
        let found = text.range(of: word, options: .literal, range: NSRange(location: start, length: text.length - start))
        return found.location == NSNotFound ? nil : found.location
    }

    /// The places of the words in the text as ranges of UTF-16 offsets, in order, the overlapping ones merged. None if
    /// the text changes its length in lower case, e.g. with "İ", so the places would be wrong.
    static func ranges(of words: [Text], in text: String) -> [Range<Int>] {
        let normalized = normalize(text)
        guard normalized.utf16.count == text.utf16.count else { return [] }
        var ranges: [Range<Int>] = []
        for word in words {
            var from = 0
            while let at = find(word, in: normalized, from: from) {
                ranges.append(at..<at + word.utf16.count)
                from = at + word.utf16.count
            }
        }
        var merged: [Range<Int>] = []
        for range in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = merged.last, range.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    private static let snippetBefore = 20

    /// The part of the note to show in one line when the name does not have all the words: from shortly before the
    /// first word found, so it is seen. Nil if the name has all of them, or the note has none.
    static func snippet(name: String, description: String, words: [Text]) -> String? {
        let normalizedName = normalize(name)
        if words.allSatisfy({ find($0, in: normalizedName) != nil }) { return nil }
        let line = description.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let normalized = normalize(line)
        guard let at = words.compactMap({ find($0, in: normalized) }).min() else { return nil }
        if at <= snippetBefore { return line }
        // From the start of a word, so the snippet does not begin with a part of one
        let units = Array(line.utf16)
        let space = units[..<min(at - snippetBefore, units.count)].lastIndex(of: 0x20)
        let start = String.Index(utf16Offset: space.map { $0 + 1 } ?? 0, in: line)
        return "…" + line[start...]
    }
}
