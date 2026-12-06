import XCTest
@testable import ScreenTime

@MainActor
final class CopyFeedbackTests: XCTestCase {
    @MainActor
    private final class ScheduleBox {
        var items: [(delay: Duration, work: @MainActor () -> Void)] = []
    }

    private func makeFeedback() -> (CopyFeedback, ScheduleBox) {
        let box = ScheduleBox()
        let feedback = CopyFeedback(schedule: { delay, work in box.items.append((delay, work)) })
        return (feedback, box)
    }

    func test_restsUntilCopied() {
        let (feedback, _) = makeFeedback()
        XCTAssertFalse(feedback.isCopied)
        XCTAssertEqual(feedback.pulse, 0)
    }

    func test_copyShowsTickAndSchedulesTheRest() {
        let (feedback, box) = makeFeedback()
        feedback.didCopy()
        XCTAssertTrue(feedback.isCopied)
        XCTAssertEqual(feedback.pulse, 1)
        XCTAssertEqual(box.items.count, 1)
        XCTAssertEqual(box.items[0].delay, .milliseconds(1700))
        XCTAssertEqual(CopyFeedback.restDelay, .milliseconds(1700))
    }

    func test_restReturnsToIdleWithoutTouchingThePulse() {
        let (feedback, box) = makeFeedback()
        feedback.didCopy()
        box.items[0].work()
        XCTAssertFalse(feedback.isCopied)
        XCTAssertEqual(feedback.pulse, 1)
    }

    func test_secondCopyWithinTheWindowIsNotClearedByTheFirstTimer() {
        let (feedback, box) = makeFeedback()
        feedback.didCopy()
        feedback.didCopy()
        XCTAssertEqual(feedback.pulse, 2)
        box.items[0].work()
        XCTAssertTrue(feedback.isCopied, "the first timer is stale and must not clear the second tick")
        box.items[1].work()
        XCTAssertFalse(feedback.isCopied)
    }
}
