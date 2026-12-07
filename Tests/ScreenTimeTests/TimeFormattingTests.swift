import XCTest
@testable import ScreenTime

final class TimeFormattingTests: XCTestCase {
    func test_zeroSeconds() {
        XCTAssertEqual(TimeFormatting.format(seconds: 0), "0h 0m")
    }

    func test_oneHourOneMinute() {
        XCTAssertEqual(TimeFormatting.format(seconds: 3661), "1h 1m")
    }

    func test_threeHoursFortyTwoMinutes() {
        XCTAssertEqual(TimeFormatting.format(seconds: 13320), "3h 42m")
    }

    func test_menuBarUsesHairSpaceBetweenHoursAndMinutes() {
        XCTAssertEqual(TimeFormatting.menuBar(seconds: 0), "0h\u{200A}0m")
        XCTAssertEqual(TimeFormatting.menuBar(seconds: 3661), "1h\u{200A}1m")
        XCTAssertEqual(TimeFormatting.menuBar(seconds: 13320), "3h\u{200A}42m")
    }

    func test_compactZeroIsEmpty() {
        XCTAssertEqual(TimeFormatting.compact(seconds: 0), "")
    }

    func test_compactUnderOneMinute() {
        XCTAssertEqual(TimeFormatting.compact(seconds: 59), "<1m")
    }

    func test_compactMinutesOnly() {
        XCTAssertEqual(TimeFormatting.compact(seconds: 35 * 60), "35m")
        XCTAssertEqual(TimeFormatting.compact(seconds: 59 * 60 + 59), "59m")
    }

    func test_compactExactHoursDropsMinutes() {
        XCTAssertEqual(TimeFormatting.compact(seconds: 3600), "1h")
        XCTAssertEqual(TimeFormatting.compact(seconds: 10 * 3600), "10h")
    }

    func test_compactHoursAndMinutes() {
        XCTAssertEqual(TimeFormatting.compact(seconds: 4 * 3600 + 20 * 60), "4h 20m")
        XCTAssertEqual(TimeFormatting.compact(seconds: 12 * 3600 + 5 * 60 + 59), "12h 5m")
    }
}
