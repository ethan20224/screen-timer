import XCTest
@testable import ScreenTime

final class DayLensTextTests: XCTestCase {
    private func cell(_ day: Int, seconds: Int, today: Bool = false) -> DayCell {
        DayCell(
            key: String(format: "2026-12-%02d", day),
            date: HistoryLayout.defaultCalendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 12))!,
            dayNumber: day,
            seconds: seconds,
            isToday: today,
            isFuture: false
        )
    }

    private func month(activeDays: Int, average: Int) -> MonthSection {
        MonthSection(
            id: "2026-12", year: 2026, month: 12, title: "December 2026",
            totalSeconds: activeDays * average, activeDays: activeDays, averageSeconds: average, rows: []
        )
    }

    func test_labelHoldsTheDayAndTheHours() {
        let text = DayLensText.make(for: cell(3, seconds: 35_100), in: nil)
        XCTAssertTrue(text.label.hasSuffix(" · 9h 45m"), text.label)
        XCTAssertTrue(text.label.contains("3"), text.label)
        XCTAssertNil(text.delta, "no month stats, no comparison")
    }

    func test_dayAboveTheMonthAverageGetsAPositiveChip() {
        let text = DayLensText.make(for: cell(3, seconds: 35_100), in: month(activeDays: 5, average: 24_900))
        XCTAssertEqual(text.delta, "+41%")
    }

    func test_dayBelowTheMonthAverageGetsAMinusChip() {
        let text = DayLensText.make(for: cell(2, seconds: 2_640), in: month(activeDays: 5, average: 24_900))
        XCTAssertEqual(text.delta, "−89%")
    }

    func test_averageDayHasNoSignOnItsChip() {
        let text = DayLensText.make(for: cell(2, seconds: 24_900), in: month(activeDays: 5, average: 24_900))
        XCTAssertEqual(text.delta, "0%")
    }

    func test_aLoneActiveDayHasNothingToBeComparedWith() {
        XCTAssertNil(DayLensText.make(for: cell(2, seconds: 5_000), in: month(activeDays: 1, average: 5_000)).delta)
    }

    func test_emptyDaySaysSoAndHasNoChip() {
        let text = DayLensText.make(for: cell(1, seconds: 0), in: month(activeDays: 5, average: 24_900))
        XCTAssertTrue(text.label.hasSuffix(" · No time tracked"), text.label)
        XCTAssertNil(text.delta)
    }

    func test_todayIsNamedInsteadOfDated() {
        let text = DayLensText.make(for: cell(6, seconds: 21_480, today: true), in: nil)
        XCTAssertEqual(text.label, "Today · 5h 58m")
    }
}

final class LensPlacementTests: XCTestCase {
    private let size = CGSize(width: 140, height: 30)

    func test_sitsAboveTheCursorWithRoomToSpare() {
        let place = LensPlacement.make(pointer: CGPoint(x: 160, y: 100), size: size, viewportWidth: 328)
        XCTAssertTrue(place.above)
        XCTAssertEqual(place.origin.y, 100 - LensPlacement.clearance - size.height)
        XCTAssertEqual(place.origin.x, 160 - size.width / 2, "centred on the cursor")
        XCTAssertEqual(place.tailFraction, 0.5, accuracy: 0.001)
    }

    func test_dropsBelowTheCursorWhenThereIsNoRoomAbove() {
        let place = LensPlacement.make(pointer: CGPoint(x: 160, y: 20), size: size, viewportWidth: 328)
        XCTAssertFalse(place.above)
        XCTAssertEqual(place.origin.y, 20 + LensPlacement.belowOffset)
    }

    func test_staysInsideTheLeftEdgeAndTheTailKeepsPointingAtTheCursor() {
        let place = LensPlacement.make(pointer: CGPoint(x: 10, y: 100), size: size, viewportWidth: 328)
        XCTAssertEqual(place.origin.x, 0)
        XCTAssertEqual(place.tailFraction, 0.1, accuracy: 0.001, "clamped so the tail stays on the bubble")
    }

    func test_staysInsideTheRightEdge() {
        let place = LensPlacement.make(pointer: CGPoint(x: 325, y: 100), size: size, viewportWidth: 328)
        XCTAssertEqual(place.origin.x, 328 - size.width)
        XCTAssertEqual(place.tailFraction, 0.9, accuracy: 0.001)
    }

    func test_aBubbleWiderThanTheViewportStillGetsAValidOrigin() {
        let place = LensPlacement.make(pointer: CGPoint(x: 100, y: 100), size: CGSize(width: 400, height: 30), viewportWidth: 328)
        XCTAssertEqual(place.origin.x, 0)
    }

    func test_tailStaysCentredUntilTheBubbleIsHeldAtAnEdge() {
        let a = LensPlacement.make(pointer: CGPoint(x: 140, y: 100), size: size, viewportWidth: 328)
        let b = LensPlacement.make(pointer: CGPoint(x: 190, y: 100), size: size, viewportWidth: 328)
        XCTAssertEqual(a.tailFraction, 0.5, accuracy: 0.001)
        XCTAssertEqual(b.tailFraction, 0.5, accuracy: 0.001)
    }

    func test_tailSlidesTowardTheCursorWhileTheBubbleIsHeldAtTheEdge() {
        let a = LensPlacement.make(pointer: CGPoint(x: 30, y: 100), size: size, viewportWidth: 328)
        let b = LensPlacement.make(pointer: CGPoint(x: 50, y: 100), size: size, viewportWidth: 328)
        XCTAssertLessThan(a.tailFraction, b.tailFraction)
    }
}
