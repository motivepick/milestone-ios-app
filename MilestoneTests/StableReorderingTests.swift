import UIKit
import Testing
@testable import Milestone

struct StableReorderingTests {
    private let tall = CGRect(x: 0, y: 100, width: 300, height: 73)
    private let short = CGRect(x: 0, y: 173, width: 300, height: 56)

    @Test func aShortRowMovesAboveATallOneOnlyWhenTheFingerStaysOverItsNewPlace() {
        #expect(!StableReorderingDropDelegate.moveKeepsTheFingerOverTheRow(at: 165, dragged: short, target: tall))
        #expect(StableReorderingDropDelegate.moveKeepsTheFingerOverTheRow(at: 150, dragged: short, target: tall))
    }

    @Test func aShortRowMovesBelowATallOneOnlyWhenTheFingerStaysOverItsNewPlace() {
        let tall = CGRect(x: 0, y: 156, width: 300, height: 73)
        let short = CGRect(x: 0, y: 100, width: 300, height: 56)
        #expect(!StableReorderingDropDelegate.moveKeepsTheFingerOverTheRow(at: 165, dragged: short, target: tall))
        #expect(StableReorderingDropDelegate.moveKeepsTheFingerOverTheRow(at: 180, dragged: short, target: tall))
    }

    @Test func rowsOfTheSameHeightSwapAsSoonAsTheFingerIsOverTheOther() {
        let other = CGRect(x: 0, y: 44, width: 300, height: 56)
        #expect(StableReorderingDropDelegate.moveKeepsTheFingerOverTheRow(at: 99, dragged: CGRect(x: 0, y: 100, width: 300, height: 56), target: other))
    }

    @Test func aShortRowThatMovedAboveATallOneStaysThereWhenDraggedBackSlowly() {
        // As logged on the simulator: the short row 1 was moved above the tall row 0, the frames keep the original index paths
        let frames = [IndexPath(item: 0, section: 1): CGRect(x: 0, y: 108, width: 300, height: 73),
                      IndexPath(item: 1, section: 1): CGRect(x: 0, y: 52, width: 300, height: 56)]
        let hold = { (y: CGFloat) in
            StableReorderingDropDelegate.shouldHold(at: y, dragged: IndexPath(item: 1, section: 1), over: IndexPath(item: 0, section: 1)) { frames[$0] }
        }
        #expect(hold(115))
        #expect(!hold(130))
        #expect(!StableReorderingDropDelegate.shouldHold(at: 80, dragged: IndexPath(item: 1, section: 1), over: IndexPath(item: 1, section: 1)) { frames[$0] })
    }

    @Test func aHeldRowIsDroppedWhereItIsShown() {
        let gap = CGRect(x: 0, y: 52, width: 300, height: 56)
        #expect(StableReorderingDropDelegate.shownIndex(of: gap, among: [CGRect(x: 0, y: 108, width: 300, height: 73), CGRect(x: 0, y: 181, width: 300, height: 74)]) == 0)
        #expect(StableReorderingDropDelegate.shownIndex(of: CGRect(x: 0, y: 125, width: 300, height: 56), among: [CGRect(x: 0, y: 52, width: 300, height: 73)]) == 1)
    }
}
