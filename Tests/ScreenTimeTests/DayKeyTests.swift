import XCTest
@testable import ScreenTime

final class DayKeyTests: XCTestCase {
    func test_forDateFormatsAsYearMonthDayInUTC() {
        let date = Date(timeIntervalSince1970: 1_700_000_000) // 2023-11-14T22:13:20Z
        XCTAssertEqual(DayKey.forDate(date, timeZone: TimeZone(identifier: "UTC")!), "2023-11-14")
    }

    func test_forDateIsAlwaysGregorianAsciiDigits() {
        let date = Date(timeIntervalSince1970: 1_791_000_000)
        let key = DayKey.forDate(date, timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertNotNil(key.range(of: #"^20\d{2}-\d{2}-\d{2}$"#, options: .regularExpression), "got \(key)")
    }
}
