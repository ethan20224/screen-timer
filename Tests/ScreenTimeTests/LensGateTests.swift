import XCTest
@testable import ScreenTime

final class LensGateTests: XCTestCase {
    func test_lensAllowedBeforeAnyScroll() {
        XCTAssertTrue(LensGate().allowsLens)
    }

    func test_anyScrollBlocksTheLens() {
        var gate = LensGate()
        gate.scrolled(cursor: .zero)
        XCTAssertFalse(gate.allowsLens)
    }

    func test_lensStaysBlockedWhileCursorIsStillAfterScrolling() {
        var gate = LensGate()
        gate.scrolled(cursor: CGPoint(x: 50, y: 50))
        XCTAssertFalse(gate.cursorMoved(to: CGPoint(x: 51, y: 50)), "1pt jitter is not deliberate")
        XCTAssertFalse(gate.allowsLens)
    }

    func test_realCursorMovementAfterScrollingLiftsSuppression() {
        var gate = LensGate()
        gate.scrolled(cursor: CGPoint(x: 50, y: 50))
        XCTAssertTrue(gate.cursorMoved(to: CGPoint(x: 60, y: 50)))
        XCTAssertTrue(gate.allowsLens)
    }

    func test_anchorFollowsTheCursorOnEveryScrollTick() {
        var gate = LensGate()
        gate.scrolled(cursor: .zero)
        // The user drags the cursor to (300, 300) while still scrolling, then stops there.
        gate.scrolled(cursor: CGPoint(x: 300, y: 300))
        XCTAssertFalse(gate.cursorMoved(to: CGPoint(x: 301, y: 300)))
        XCTAssertTrue(gate.cursorMoved(to: CGPoint(x: 310, y: 300)))
    }

    func test_movementBetweenScrollTicksCannotLeaveTheLensUnblockedForLong() {
        var gate = LensGate()
        gate.scrolled(cursor: .zero)
        XCTAssertTrue(gate.cursorMoved(to: CGPoint(x: 30, y: 0)))
        gate.scrolled(cursor: CGPoint(x: 30, y: 0))
        XCTAssertFalse(gate.allowsLens, "the next scroll tick re-suppresses")
    }

    func test_liftingIsReportedOnlyOnce() {
        var gate = LensGate()
        gate.scrolled(cursor: .zero)
        XCTAssertTrue(gate.cursorMoved(to: CGPoint(x: 20, y: 0)))
        XCTAssertFalse(gate.cursorMoved(to: CGPoint(x: 40, y: 0)))
    }

    func test_cursorMovesWithoutAnyScrollNeverReportLifting() {
        var gate = LensGate()
        XCTAssertFalse(gate.cursorMoved(to: CGPoint(x: 99, y: 99)))
        XCTAssertTrue(gate.allowsLens)
    }

    func test_scrollOffsetChangeCountsOnlyAboveHalfAPoint() {
        XCTAssertFalse(LensGate.isScrollMovement(from: 100, to: 100.3))
        XCTAssertFalse(LensGate.isScrollMovement(from: 100, to: 99.7))
        XCTAssertTrue(LensGate.isScrollMovement(from: 100, to: 101))
        XCTAssertTrue(LensGate.isScrollMovement(from: 100, to: 50))
    }

    // MARK: - Dismiss when the cursor is no longer over the hovered day

    private let day = CGRect(x: 100, y: 100, width: 40, height: 38)

    func test_lensStaysWhileCursorIsOverTheHoveredDay() {
        XCTAssertFalse(LensGate.shouldDismiss(lensVisible: true, pointer: CGPoint(x: 120, y: 120), hoveredFrame: day))
    }

    func test_lensDismissesWhenCursorIsOutsideTheHoveredDay() {
        XCTAssertTrue(LensGate.shouldDismiss(lensVisible: true, pointer: CGPoint(x: 200, y: 120), hoveredFrame: day))
        XCTAssertTrue(LensGate.shouldDismiss(lensVisible: true, pointer: CGPoint(x: 120, y: 60), hoveredFrame: day))
    }

    func test_edgeToleranceKeepsLensOnTheDaysBorderPixels() {
        XCTAssertFalse(LensGate.shouldDismiss(lensVisible: true, pointer: CGPoint(x: 141, y: 120), hoveredFrame: day))
        XCTAssertTrue(LensGate.shouldDismiss(lensVisible: true, pointer: CGPoint(x: 145, y: 120), hoveredFrame: day))
    }

    func test_nothingToDismissWhenLensIsAlreadyHidden() {
        XCTAssertFalse(LensGate.shouldDismiss(lensVisible: false, pointer: CGPoint(x: 999, y: 999), hoveredFrame: day))
    }

    func test_scrollTickHasNothingToHideWhenNoDayIsHoveredAndNoLensExists() {
        XCTAssertFalse(LensGate.scrollHasLensToHide(isHovering: false, lensVisible: false, lensPresent: false))
    }

    func test_scrollTickMustHideForAHoveredDayAVisibleLensOrAFadingLens() {
        XCTAssertTrue(LensGate.scrollHasLensToHide(isHovering: true, lensVisible: false, lensPresent: false))
        XCTAssertTrue(LensGate.scrollHasLensToHide(isHovering: false, lensVisible: true, lensPresent: true))
        XCTAssertTrue(LensGate.scrollHasLensToHide(isHovering: false, lensVisible: false, lensPresent: true))
    }
}
