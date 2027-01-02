import Foundation
import Testing
@testable import Milestone

struct TaskSearchTests {
    private func task(_ name: String, _ description: String = "", list: TaskListType = .inbox) -> TaskItem {
        TaskItem(id: UUID(), name: name, description: description, closed: list == .closed, list: list)
    }

    private func found(_ query: String, inbox: [TaskItem] = [], later: [TaskItem] = [], closed: [TaskItem] = []) -> [[String]] {
        TaskSearch.Index().search(inbox: inbox, later: later, closed: closed, query: query).map { $0.tasks.map(\.name) }
    }

    @Test func anEmptyQueryFindsNothing() {
        #expect(found("  ", inbox: [task("Buy milk")]).isEmpty)
    }

    @Test func theCaseAndЁDoNotMatter() {
        #expect(found("ёлк", inbox: [task("Купить ЁЛКУ"), task("Елка на даче"), task("Купить хлеб")]) == [["Купить ЁЛКУ", "Елка на даче"]])
    }

    @Test func allTheWordsAreNeededInAnyOrderInTheNameOrInTheNote() {
        let inbox = [task("Renew passport", "Book an appointment"), task("Renew car insurance"), task("Book a table")]
        #expect(found("book renew", inbox: inbox) == [["Renew passport"]])
    }

    @Test func theResultsAreGroupedByListInTheirOrder() {
        let groups = TaskSearch.Index().search(
            inbox: [task("Call the plumber")],
            later: [task("Call the dentist", list: .later), task("Call the bank", list: .later)],
            closed: [task("Call mom", list: .closed)],
            query: "call"
        )
        #expect(groups.map(\.list) == [.inbox, .later, .closed])
        #expect(groups.map { $0.tasks.map(\.name) } == [["Call the plumber"], ["Call the dentist", "Call the bank"], ["Call mom"]])
    }

    @Test func theWordsAreHighlightedEverywhereTheOverlappingOnesTogether() {
        #expect(TaskSearch.ranges(of: TaskSearch.words("ел лк"), in: "Ёлка и елки") == [0..<3, 7..<10])
        #expect(TaskSearch.ranges(of: TaskSearch.words("stan"), in: "İstanbul").isEmpty)
    }

    @Test func theNoteIsShownFromShortlyBeforeTheWordOnlyIfTheNameDoesNotHaveIt() {
        let words = TaskSearch.words("keyword")
        let note = "Lorem ipsum dolor sit amet, consectetur adipiscing elit, the keyword is here"
        #expect(TaskSearch.snippet(name: "Task", description: note, words: words) == "…adipiscing elit, the keyword is here")
        #expect(TaskSearch.snippet(name: "Task", description: "The\nkeyword", words: words) == "The keyword")
        #expect(TaskSearch.snippet(name: "The keyword", description: note, words: words) == nil)
    }

    @Test func aChangedTaskIsFoundByItsNewText() {
        let index = TaskSearch.Index()
        var renamed = task("Buy milk")
        #expect(index.search(inbox: [renamed], later: [], closed: [], query: "milk").count == 1)
        renamed.name = "Buy bread"
        #expect(index.search(inbox: [renamed], later: [], closed: [], query: "milk").isEmpty)
        renamed.description = "Whole grain"
        #expect(index.search(inbox: [renamed], later: [], closed: [], query: "grain").count == 1)
    }

    /// Even in a debug build, the way the app is installed on a phone
    @Test func typingInASearchOfManyTasksTakesLessThanAFrame() {
        let tasks = (0..<5000).map { task("Задача номер \($0) про что-то важное", String(repeating: "Lorem ipsum dolor sit amet ", count: 8)) }
        let index = TaskSearch.Index()
        _ = index.search(inbox: tasks, later: [], closed: [], query: "в")
        let time = ContinuousClock().measure { _ = index.search(inbox: tasks, later: [], closed: [], query: "важное ipsum") }
        #expect(time < .milliseconds(16))
    }
}
