import XCTest
@testable import ScreenTime

final class AccentSelectionTests: XCTestCase {
    private let solid = AccentPair(start: "298C73", end: nil)
    private let fused = AccentPair(start: "298C73", end: "3B82F6")

    func test_solidModeTapReplacesAccentAndDropsFusion() {
        let result = AccentSelection.tap("EC4899", slot: .to, fusing: false, current: fused)
        XCTAssertEqual(result.pair, AccentPair(start: "EC4899", end: nil))
        XCTAssertEqual(result.nextSlot, .from)
    }

    func test_fuseModeFirstTapSetsFromThenAdvancesToTo() {
        let result = AccentSelection.tap("EC4899", slot: .from, fusing: true, current: solid)
        XCTAssertEqual(result.pair, AccentPair(start: "EC4899", end: nil))
        XCTAssertEqual(result.nextSlot, .to)
    }

    func test_fuseModeSecondTapSetsToAndReturnsToFrom() {
        let result = AccentSelection.tap("3B82F6", slot: .to, fusing: true, current: solid)
        XCTAssertEqual(result.pair, fused)
        XCTAssertEqual(result.nextSlot, .from)
    }

    func test_fuseModeChangingFromKeepsExistingEnd() {
        let result = AccentSelection.tap("F97316", slot: .from, fusing: true, current: fused)
        XCTAssertEqual(result.pair, AccentPair(start: "F97316", end: "3B82F6"))
    }

    func test_pickingSameColorForBothEndsCollapsesToSolidAndWaitsForSecond() {
        let result = AccentSelection.tap("298c73", slot: .to, fusing: true, current: solid)
        XCTAssertEqual(result.pair, AccentPair(start: "298C73", end: nil))
        XCTAssertEqual(result.nextSlot, .to)
    }

    func test_pickingFromEqualToExistingEndCollapsesToSolid() {
        let result = AccentSelection.tap("3B82F6", slot: .from, fusing: true, current: fused)
        XCTAssertEqual(result.pair, AccentPair(start: "3B82F6", end: nil))
        XCTAssertEqual(result.nextSlot, .to)
    }

    func test_isSelectedMatchesEitherEndCaseInsensitively() {
        XCTAssertTrue(AccentSelection.isSelected("298c73", in: fused))
        XCTAssertTrue(AccentSelection.isSelected("3b82f6", in: fused))
        XCTAssertFalse(AccentSelection.isSelected("EF4444", in: fused))
        XCTAssertFalse(AccentSelection.isSelected("3B82F6", in: solid))
    }
}
