import CoreGraphics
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
}
