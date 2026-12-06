import XCTest
@testable import ScreenTime

final class HistoryLayoutTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func cells(_ section: MonthSection) -> [DayCell] {
        section.rows.flatMap { $0 }.compactMap { $0 }
    }

    func test_monthsAreNewestFirstAndSpanEarliestDataToToday() {
        let days = ["2026-07-06": 3600, "2026-10-01": 7200]
        let months = HistoryLayout.months(days: days, today: date(2026, 10, 16), calendar: calendar)
        XCTAssertEqual(months.map(\.id), ["2026-10", "2026-09", "2026-08", "2026-07"])
    }

    func test_emptyIntermediateMonthsArePresentWithZeroTotals() {
        let days = ["2026-07-06": 3600]
        let months = HistoryLayout.months(days: days, today: date(2026, 9, 2), calendar: calendar)
        let august = months.first { $0.id == "2026-08" }
        XCTAssertNotNil(august)
        XCTAssertEqual(august?.totalSeconds, 0)
        XCTAssertEqual(august?.activeDays, 0)
        XCTAssertEqual(august?.averageSeconds, 0)
    }

    func test_noDataStillShowsCurrentMonth() {
        let months = HistoryLayout.months(days: [:], today: date(2026, 10, 16), calendar: calendar)
        XCTAssertEqual(months.map(\.id), ["2026-10"])
    }

    func test_titleNamesMonthAndYear() {
        let months = HistoryLayout.months(days: [:], today: date(2026, 10, 16), calendar: calendar)
        XCTAssertEqual(months.first?.title, "October 2026")
    }

    func test_titleIsReadableEvenWithDefaultCalendarLocale() {
        let months = HistoryLayout.months(days: [:], today: date(2026, 10, 16))
        let title = months[0].title
        XCTAssertNotNil(title.range(of: #"^[A-Z][a-z]+ \d{4}$"#, options: .regularExpression), "got \(title)")
    }

    func test_octoberFirstIsThursdayWithThreeLeadingBlanksMondayFirst() {
        let months = HistoryLayout.months(days: [:], today: date(2026, 10, 16), calendar: calendar)
        let first = months[0].rows[0]
        XCTAssertEqual(first.count, 7)
        XCTAssertNil(first[0])
        XCTAssertNil(first[1])
        XCTAssertNil(first[2])
        XCTAssertEqual(first[3]?.dayNumber, 1)
    }

    func test_mondayFirstMonthHasNoLeadingBlanks() {
        // 2026-06-01 is a Monday.
        let months = HistoryLayout.months(days: [:], today: date(2026, 6, 10), calendar: calendar)
        XCTAssertEqual(months[0].rows[0][0]?.dayNumber, 1)
    }

    func test_sundayFirstOfMonthHasSixLeadingBlanks() {
        // 2026-03-01 is a Sunday.
        let months = HistoryLayout.months(days: [:], today: date(2026, 3, 10), calendar: calendar)
        let first = months[0].rows[0]
        XCTAssertEqual(first.prefix(6).compactMap { $0 }.count, 0)
        XCTAssertEqual(first[6]?.dayNumber, 1)
    }

    func test_everyRowHasSevenSlots() {
        let months = HistoryLayout.months(days: [:], today: date(2026, 10, 16), calendar: calendar)
        XCTAssertTrue(months[0].rows.allSatisfy { $0.count == 7 })
    }

    func test_leapFebruaryHas29Days() {
        let months = HistoryLayout.months(days: [:], today: date(2028, 2, 10), calendar: calendar)
        XCTAssertEqual(cells(months[0]).count, 29)
    }

    func test_yearBoundaryOrdersDecemberBeforeJanuaryNewestFirst() {
        let days = ["2025-12-30": 600]
        let months = HistoryLayout.months(days: days, today: date(2026, 1, 3), calendar: calendar)
        XCTAssertEqual(months.map(\.id), ["2026-01", "2025-12"])
    }

    func test_totalsActiveDaysAndAverage() {
        let days = ["2026-10-01": 3600, "2026-10-02": 7200, "2026-10-03": 0, "2026-09-30": 999]
        let months = HistoryLayout.months(days: days, today: date(2026, 10, 16), calendar: calendar)
        let october = months[0]
        XCTAssertEqual(october.totalSeconds, 10800)
        XCTAssertEqual(october.activeDays, 2)
        XCTAssertEqual(october.averageSeconds, 5400)
    }

    func test_cellCarriesSecondsForItsKey() {
        let days = ["2026-10-09": 4500]
        let months = HistoryLayout.months(days: days, today: date(2026, 10, 16), calendar: calendar)
        let cell = cells(months[0]).first { $0.dayNumber == 9 }
        XCTAssertEqual(cell?.seconds, 4500)
        XCTAssertEqual(cell?.key, "2026-10-09")
    }

    func test_todayAndFutureFlags() {
        let months = HistoryLayout.months(days: [:], today: date(2026, 10, 16), calendar: calendar)
        let all = cells(months[0])
        XCTAssertTrue(all.first { $0.dayNumber == 16 }!.isToday)
        XCTAssertFalse(all.first { $0.dayNumber == 15 }!.isToday)
        XCTAssertFalse(all.first { $0.dayNumber == 16 }!.isFuture)
        XCTAssertTrue(all.first { $0.dayNumber == 17 }!.isFuture)
        XCTAssertFalse(all.first { $0.dayNumber == 15 }!.isFuture)
    }

    func test_pastMonthsHaveNoFutureCells() {
        let days = ["2026-09-10": 100]
        let months = HistoryLayout.months(days: days, today: date(2026, 10, 16), calendar: calendar)
        XCTAssertTrue(cells(months[1]).allSatisfy { !$0.isFuture })
    }

    func test_keyMatchesDayKeyFormat() {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = .current
        let sample = local.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12))!
        XCTAssertEqual(HistoryLayout.key(year: 2026, month: 3, day: 7), DayKey.forDate(sample))
    }

    func test_malformedKeysAreIgnored() {
        let days = ["garbage": 5, "2026-13-40": 5, "2026-10-02": 60]
        let months = HistoryLayout.months(days: days, today: date(2026, 10, 16), calendar: calendar)
        XCTAssertEqual(months.map(\.id), ["2026-10"])
        XCTAssertEqual(months[0].totalSeconds, 60)
    }

    func test_dataInFutureMonthIsNotHidden() {
        let days = ["2026-11-02": 60]
        let months = HistoryLayout.months(days: days, today: date(2026, 10, 16), calendar: calendar)
        XCTAssertEqual(months.map(\.id), ["2026-11", "2026-10"])
    }

    func test_allTimeTotalSumsEveryDay() {
        let days = ["2026-07-06": 100, "2026-10-01": 200, "bad": 999]
        XCTAssertEqual(HistoryLayout.allTimeSeconds(days: days), 300)
    }

    // MARK: - Crossing into a new month

    func test_newMonthAppearsOnTopAndPreviousMonthKeepsItsData() {
        let days = ["2026-10-30": 3600, "2026-10-31": 7200]
        let before = HistoryLayout.months(days: days, today: date(2026, 10, 31), calendar: calendar)
        XCTAssertEqual(before.map(\.id), ["2026-10"])

        // Midnight passes; the tracker has started counting the first of November.
        var after = days
        after["2026-11-01"] = 15
        let months = HistoryLayout.months(days: after, today: date(2026, 11, 1), calendar: calendar)

        XCTAssertEqual(months.map(\.id), ["2026-11", "2026-10"])
        XCTAssertEqual(months[1].totalSeconds, 10800)
        XCTAssertEqual(months[1].activeDays, 2)
        let today = cells(months[0]).first { $0.isToday }
        XCTAssertEqual(today?.key, "2026-11-01")
        XCTAssertEqual(today?.seconds, 15)
        XCTAssertEqual(cells(months[1]).filter(\.isToday).count, 0, "October's last day is no longer today")
    }

    func test_newMonthShowsEvenWhenNothingIsTrackedYet() {
        let months = HistoryLayout.months(days: ["2026-10-31": 7200], today: date(2026, 11, 1), calendar: calendar)
        XCTAssertEqual(months.map(\.id), ["2026-11", "2026-10"])
        XCTAssertEqual(months[0].activeDays, 0)
        XCTAssertEqual(months[0].totalSeconds, 0)
    }

    func test_yearRolloverAddsJanuaryOnTop() {
        let months = HistoryLayout.months(days: ["2026-12-31": 600], today: date(2027, 1, 1), calendar: calendar)
        XCTAssertEqual(months.map(\.id), ["2027-01", "2026-12"])
    }

    func test_topmostMonthIsTheNewestVisibleOne() {
        let months = HistoryLayout.months(days: ["2026-07-06": 600], today: date(2026, 10, 16), calendar: calendar)
        XCTAssertEqual(HistoryLayout.topmostMonthID(visible: ["2026-08", "2026-09"], in: months), "2026-09")
        XCTAssertEqual(HistoryLayout.topmostMonthID(visible: ["2026-09", "2026-09", "2026-10"], in: months), "2026-10")
    }

    func test_topmostMonthIgnoresIdsThatAreNotMonths() {
        let months = HistoryLayout.months(days: ["2026-07-06": 600], today: date(2026, 10, 16), calendar: calendar)
        XCTAssertEqual(HistoryLayout.topmostMonthID(visible: ["nonsense", "2026-08"], in: months), "2026-08")
        XCTAssertNil(HistoryLayout.topmostMonthID(visible: ["nonsense"], in: months))
        XCTAssertNil(HistoryLayout.topmostMonthID(visible: [], in: months))
    }

    func test_returningAfterAWholeMonthAwayKeepsTheEmptyMonthBetween() {
        let months = HistoryLayout.months(days: ["2026-09-15": 600], today: date(2026, 11, 2), calendar: calendar)
        XCTAssertEqual(months.map(\.id), ["2026-11", "2026-10", "2026-09"])
        XCTAssertEqual(months[1].totalSeconds, 0)
    }
}
