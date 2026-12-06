import AppKit

/// The panel's haptic vocabulary. macOS exposes only three trackpad patterns with no strength or
/// duration control, so every cue is a pattern plus rhythm.
enum HapticCue: CaseIterable, Sendable {
    /// You crossed something: a day, a swatch, a month.
    case tick
    /// Two ticks: today's cell.
    case doubleTick
    /// You committed: a pick, a flip, a toggle switching on.
    case thud
    /// A big state change: a mode switch, the month's best day.
    case click
    /// Two clicks: the panel opening.
    case doubleClick
    /// Click, then a tick: a panel or section finishing a spring animation.
    case settle
    /// Three firm clicks: something failed. Light ticks read as a hiccup, not a refusal.
    case nope

    struct Step: Equatable, Sendable {
        let pattern: NSHapticFeedbackManager.FeedbackPattern
        /// Offset from the start of the cue.
        let delay: Duration
    }

    func steps(_ tuning: HapticTuning) -> [Step] {
        switch self {
        case .tick: [Step(pattern: .alignment, delay: .zero)]
        case .thud: [Step(pattern: .generic, delay: .zero)]
        case .click: [Step(pattern: .levelChange, delay: .zero)]
        case .doubleTick:
            [Step(pattern: .alignment, delay: .zero), Step(pattern: .alignment, delay: tuning.doubleGap)]
        case .doubleClick:
            [Step(pattern: .levelChange, delay: .zero), Step(pattern: .levelChange, delay: tuning.doubleGap)]
        case .settle:
            [Step(pattern: .levelChange, delay: .zero), Step(pattern: .alignment, delay: tuning.settleGap)]
        case .nope:
            (0..<3).map { Step(pattern: .levelChange, delay: tuning.nopeGap * $0) }
        }
    }

    /// Hover cues fire the instant the cursor crosses something. Result cues wait for the redraw so the
    /// buzz lands with the pixels, after the trackpad's own click for the press that caused them.
    var defaultTiming: HapticTiming {
        switch self {
        case .tick, .doubleTick: .immediate
        case .thud, .click, .doubleClick, .settle, .nope: .afterDraw
        }
    }

    /// Hover cues are rate-limited so a fast scrub stays crisp instead of turning to mush.
    /// Commit cues are never dropped: the user pressed something and expects an answer.
    var isRateLimited: Bool {
        switch self {
        case .tick, .doubleTick: true
        case .thud, .click, .doubleClick, .settle, .nope: false
        }
    }
}

enum HapticTiming: Sendable {
    case immediate
    case afterDraw

    var systemTime: NSHapticFeedbackManager.PerformanceTime {
        switch self {
        case .immediate: .now
        case .afterDraw: .drawCompleted
        }
    }
}

/// Every timing the cues depend on, in one place so it can be tuned by feel.
struct HapticTuning: Equatable, Sendable {
    /// Fewest time between two hover cues. Closer ones are dropped.
    var minTickInterval: Duration = .milliseconds(35)
    var doubleGap: Duration = .milliseconds(80)
    var settleGap: Duration = .milliseconds(70)
    var nopeGap: Duration = .milliseconds(60)
}

/// Which cue a calendar day gets as the cursor crosses it, so the heatmap can be read by touch:
/// an ordinary day ticks, a heavier-than-average day thuds, the month's best day clicks, today doubles.
enum HistoryHaptics {
    static func cue(for cell: DayCell, in month: MonthSection?) -> HapticCue? {
        if cell.isFuture { return nil }
        if cell.isToday { return .doubleTick }
        guard let month, month.activeDays >= 2, cell.seconds > 0 else { return .tick }
        let best = month.rows.lazy.flatMap { $0 }.compactMap { $0?.seconds }.max() ?? 0
        if cell.seconds == best { return .click }
        if cell.seconds > month.averageSeconds { return .thud }
        return .tick
    }

    /// Scrolling into a new month ticks; into a new year it clicks. Month ids are `yyyy-MM`.
    static func cueForMonthChange(from old: String, to new: String) -> HapticCue {
        old.prefix(4) == new.prefix(4) ? .tick : .click
    }
}

@MainActor
final class HapticPlayer {
    static let shared = HapticPlayer()
    nonisolated static let enabledKey = "hapticsEnabled"

    var tuning: HapticTuning

    private let performer: () -> NSHapticFeedbackPerformer
    private let schedule: (Duration, @escaping @MainActor () -> Void) -> Void
    private let now: () -> ContinuousClock.Instant
    private let isEnabled: () -> Bool
    private var lastFired: ContinuousClock.Instant?

    /// The system warns the performer can change while the app runs (trackpad vs. none), so it is
    /// asked for again on every cue.
    init(
        tuning: HapticTuning = HapticTuning(),
        performer: @escaping () -> NSHapticFeedbackPerformer = { NSHapticFeedbackManager.defaultPerformer },
        schedule: @escaping (Duration, @escaping @MainActor () -> Void) -> Void = { delay, work in
            Task { @MainActor in
                try? await Task.sleep(for: delay)
                work()
            }
        },
        now: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now },
        isEnabled: @escaping () -> Bool = { HapticPlayer.isEnabled(in: .standard) }
    ) {
        self.tuning = tuning
        self.performer = performer
        self.schedule = schedule
        self.now = now
        self.isEnabled = isEnabled
    }

    nonisolated static func isEnabled(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Returns whether the cue fired. The system may still suppress it, for example when no finger is on the trackpad.
    @discardableResult
    func play(_ cue: HapticCue, timing: HapticTiming? = nil) -> Bool {
        guard isEnabled() else { return false }
        let moment = now()
        if cue.isRateLimited, let last = lastFired, moment - last < tuning.minTickInterval {
            return false
        }
        lastFired = moment

        for (index, step) in cue.steps(tuning).enumerated() {
            if index == 0 {
                performer().perform(step.pattern, performanceTime: (timing ?? cue.defaultTiming).systemTime)
            } else {
                schedule(step.delay) { [performer] in
                    performer().perform(step.pattern, performanceTime: .now)
                }
            }
        }
        return true
    }
}
