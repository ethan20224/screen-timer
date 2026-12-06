import AppKit
import XCTest
@testable import ScreenTime

private final class FakePerformer: NSObject, NSHapticFeedbackPerformer {
    var performed: [(pattern: NSHapticFeedbackManager.FeedbackPattern, time: NSHapticFeedbackManager.PerformanceTime)] = []

    func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern, performanceTime: NSHapticFeedbackManager.PerformanceTime) {
        performed.append((pattern, performanceTime))
    }
}

@MainActor
final class HapticsTests: XCTestCase {
    private struct Harness {
        let player: HapticPlayer
        let performer: FakePerformer
        let clock: ClockBox
        let scheduled: ScheduleBox
    }

    @MainActor
    private final class ClockBox {
        var instant = ContinuousClock.now
        func advance(milliseconds: Int) { instant = instant.advanced(by: .milliseconds(milliseconds)) }
    }

    @MainActor
    private final class ScheduleBox {
        var items: [(delay: Duration, work: @MainActor () -> Void)] = []
        func runAll() { items.forEach { $0.work() }; items.removeAll() }
    }

    private func makeHarness(enabled: Bool = true, tuning: HapticTuning = HapticTuning()) -> Harness {
        let performer = FakePerformer()
        let clock = ClockBox()
        let scheduled = ScheduleBox()
        let player = HapticPlayer(
            tuning: tuning,
            performer: { performer },
            schedule: { delay, work in scheduled.items.append((delay, work)) },
            now: { clock.instant },
            isEnabled: { enabled }
        )
        return Harness(player: player, performer: performer, clock: clock, scheduled: scheduled)
    }

    // MARK: - Cue vocabulary

    func test_singleCuesMapToTheirSystemPattern() {
        let tuning = HapticTuning()
        XCTAssertEqual(HapticCue.tick.steps(tuning).map(\.pattern), [.alignment])
        XCTAssertEqual(HapticCue.thud.steps(tuning).map(\.pattern), [.generic])
        XCTAssertEqual(HapticCue.click.steps(tuning).map(\.pattern), [.levelChange])
    }

    func test_compoundCuesUseTheTuningGaps() {
        var tuning = HapticTuning()
        tuning.doubleGap = .milliseconds(80)
        tuning.settleGap = .milliseconds(70)
        tuning.nopeGap = .milliseconds(45)

        XCTAssertEqual(HapticCue.doubleClick.steps(tuning).map(\.pattern), [.levelChange, .levelChange])
        XCTAssertEqual(HapticCue.doubleClick.steps(tuning).map(\.delay), [.zero, .milliseconds(80)])
        XCTAssertEqual(HapticCue.doubleTick.steps(tuning).map(\.pattern), [.alignment, .alignment])
        XCTAssertEqual(HapticCue.doubleTick.steps(tuning).map(\.delay), [.zero, .milliseconds(80)])
        XCTAssertEqual(HapticCue.settle.steps(tuning).map(\.pattern), [.levelChange, .alignment])
        XCTAssertEqual(HapticCue.settle.steps(tuning).map(\.delay), [.zero, .milliseconds(70)])
        XCTAssertEqual(HapticCue.nope.steps(tuning).map(\.pattern), [.levelChange, .levelChange, .levelChange])
        XCTAssertEqual(HapticCue.nope.steps(tuning).map(\.delay), [.zero, .milliseconds(45), .milliseconds(90)])
    }

    func test_everyCueStartsImmediately() {
        for cue in HapticCue.allCases {
            XCTAssertEqual(cue.steps(HapticTuning()).first?.delay, .zero, "\(cue) must fire its first step at once")
        }
    }

    // MARK: - Timing

    func test_hoverCuesFireNowAndResultCuesWaitForTheRedraw() {
        XCTAssertEqual(HapticCue.tick.defaultTiming, .immediate)
        XCTAssertEqual(HapticCue.doubleTick.defaultTiming, .immediate)
        for cue in [HapticCue.thud, .click, .doubleClick, .settle, .nope] {
            XCTAssertEqual(cue.defaultTiming, .afterDraw, "\(cue)")
        }
    }

    func test_playUsesTheCuesDefaultTimingAndAllowsAnOverride() {
        let h = makeHarness()
        h.player.play(.tick)
        h.player.play(.thud)
        h.player.play(.thud, timing: .immediate)
        XCTAssertEqual(h.performer.performed.map(\.time), [.now, .drawCompleted, .now])
    }

    func test_laterStepsAreTimedByUsNotByTheDrawPass() {
        let h = makeHarness()
        h.player.play(.settle)
        XCTAssertEqual(h.performer.performed.map(\.pattern), [.levelChange], "second step must wait")
        XCTAssertEqual(h.scheduled.items.map(\.delay), [.milliseconds(70)])

        h.scheduled.runAll()
        XCTAssertEqual(h.performer.performed.map(\.pattern), [.levelChange, .alignment])
        XCTAssertEqual(h.performer.performed.last?.time, .now)
    }

    // MARK: - Rate limit

    func test_tickInsideTheMinimumIntervalIsDropped() {
        let h = makeHarness()
        XCTAssertTrue(h.player.play(.tick))
        h.clock.advance(milliseconds: 10)
        XCTAssertFalse(h.player.play(.tick))
        XCTAssertEqual(h.performer.performed.count, 1)
    }

    func test_tickAfterTheMinimumIntervalPlays() {
        let h = makeHarness()
        h.player.play(.tick)
        h.clock.advance(milliseconds: 36)
        XCTAssertTrue(h.player.play(.tick))
        XCTAssertEqual(h.performer.performed.count, 2)
    }

    func test_aDroppedTickDoesNotExtendTheQuietWindow() {
        let h = makeHarness()
        h.player.play(.tick)
        h.clock.advance(milliseconds: 20)
        XCTAssertFalse(h.player.play(.tick))
        h.clock.advance(milliseconds: 20)
        XCTAssertTrue(h.player.play(.tick), "40ms since the last tick that actually fired")
    }

    func test_commitCuesAreNeverDroppedByTheLimiter() {
        let h = makeHarness()
        h.player.play(.tick)
        XCTAssertTrue(h.player.play(.thud))
        XCTAssertTrue(h.player.play(.click))
        XCTAssertEqual(h.performer.performed.count, 3)
    }

    func test_aTickRightAfterACommitIsDropped() {
        let h = makeHarness()
        h.player.play(.thud)
        h.clock.advance(milliseconds: 10)
        XCTAssertFalse(h.player.play(.tick), "a hover tick must not stack on a commit")
    }

    func test_minimumIntervalFollowsTheTuning() {
        var tuning = HapticTuning()
        tuning.minTickInterval = .milliseconds(100)
        let h = makeHarness(tuning: tuning)
        h.player.play(.tick)
        h.clock.advance(milliseconds: 60)
        XCTAssertFalse(h.player.play(.tick))
        h.clock.advance(milliseconds: 45)
        XCTAssertTrue(h.player.play(.tick))
    }

    // MARK: - Off switch

    func test_disabledPlayerFiresNothingAndSchedulesNothing() {
        let h = makeHarness(enabled: false)
        XCTAssertFalse(h.player.play(.tick))
        XCTAssertFalse(h.player.play(.settle))
        XCTAssertTrue(h.performer.performed.isEmpty)
        XCTAssertTrue(h.scheduled.items.isEmpty)
    }

    func test_enabledDefaultsToOnWhenNothingIsStored() {
        let defaults = UserDefaults(suiteName: "HapticsTests.\(UUID().uuidString)")!
        XCTAssertTrue(HapticPlayer.isEnabled(in: defaults))
        defaults.set(false, forKey: HapticPlayer.enabledKey)
        XCTAssertFalse(HapticPlayer.isEnabled(in: defaults))
    }
}

final class HistoryHapticsTests: XCTestCase {
    private func cell(_ day: Int, seconds: Int, today: Bool = false, future: Bool = false) -> DayCell {
        DayCell(
            key: String(format: "2026-12-%02d", day),
            date: Date(timeIntervalSince1970: 0),
            dayNumber: day,
            seconds: seconds,
            isToday: today,
            isFuture: future
        )
    }

    private func month(_ cells: [DayCell], activeDays: Int, average: Int) -> MonthSection {
        MonthSection(
            id: "2026-12", year: 2026, month: 12, title: "December 2026",
            totalSeconds: cells.map(\.seconds).reduce(0, +),
            activeDays: activeDays, averageSeconds: average,
            rows: [cells.map { Optional($0) }]
        )
    }

    private var busyMonth: (cells: [DayCell], month: MonthSection) {
        let cells = [cell(1, seconds: 3_600), cell(2, seconds: 7_200), cell(3, seconds: 36_000), cell(4, seconds: 0)]
        return (cells, month(cells, activeDays: 3, average: 15_600))
    }

    func test_futureDaysAreDeadKeys() {
        XCTAssertNil(HistoryHaptics.cue(for: cell(20, seconds: 0, future: true), in: busyMonth.month))
    }

    func test_todayDoublesEvenWhenItIsTheBestDay() {
        let cells = [cell(1, seconds: 100), cell(2, seconds: 9_000, today: true)]
        let m = month(cells, activeDays: 2, average: 4_550)
        XCTAssertEqual(HistoryHaptics.cue(for: cells[1], in: m), .doubleTick)
    }

    func test_bestDayOfTheMonthClicks() {
        let (cells, m) = busyMonth
        XCTAssertEqual(HistoryHaptics.cue(for: cells[2], in: m), .click)
    }

    func test_aboveAverageDayThuds() {
        let cells = [cell(1, seconds: 3_600), cell(2, seconds: 20_000), cell(3, seconds: 36_000)]
        let m = month(cells, activeDays: 3, average: 19_866)
        XCTAssertEqual(HistoryHaptics.cue(for: cells[1], in: m), .thud)
    }

    func test_belowAverageAndEmptyDaysTick() {
        let (cells, m) = busyMonth
        XCTAssertEqual(HistoryHaptics.cue(for: cells[0], in: m), .tick)
        XCTAssertEqual(HistoryHaptics.cue(for: cells[3], in: m), .tick)
    }

    func test_aLoneActiveDayHasNothingToBeComparedWith() {
        let cells = [cell(1, seconds: 5_000), cell(2, seconds: 0)]
        let m = month(cells, activeDays: 1, average: 5_000)
        XCTAssertEqual(HistoryHaptics.cue(for: cells[0], in: m), .tick)
        XCTAssertEqual(HistoryHaptics.cue(for: cells[0], in: nil), .tick)
    }

    func test_newMonthTicksAndNewYearClicks() {
        XCTAssertEqual(HistoryHaptics.cueForMonthChange(from: "2026-11", to: "2026-10"), .tick)
        XCTAssertEqual(HistoryHaptics.cueForMonthChange(from: "2026-01", to: "2025-12"), .click)
    }

    func test_defaultFailureGapIsTunedFromTheLab() {
        XCTAssertEqual(HapticTuning().nopeGap, .milliseconds(60))
    }
}
