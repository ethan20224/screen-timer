import XCTest
@testable import ScreenTime

final class LiveSecondsTests: XCTestCase {
    func testNeverGoesBackwardWithinDay() {
        var value = (day: "2026-10-16", seconds: 100)
        let live = LiveSeconds(source: { value })
        value.seconds = 110; live.refresh()
        XCTAssertEqual(live.seconds, 110)
        value.seconds = 100; live.refresh()
        XCTAssertEqual(live.seconds, 110)
    }

    func testNewDayResets() {
        var value = (day: "2026-10-16", seconds: 500)
        let live = LiveSeconds(source: { value })
        value = (day: "2026-10-17", seconds: 3)
        live.refresh()
        XCTAssertEqual(live.seconds, 3)
    }

    func testSecondsSuffix() {
        XCTAssertEqual(TimeFormatting.secondsSuffix(seconds: 3605), ":05")
        XCTAssertEqual(TimeFormatting.secondsSuffix(seconds: 3645), ":45")
    }
}
