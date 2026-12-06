import Foundation

/// Once-a-second display clock for the popover. Monotonic within a day so a late
/// idle correction pauses the number instead of stepping it backward.
final class LiveSeconds: ObservableObject {
    @Published private(set) var seconds: Int

    private let source: () -> (day: String, seconds: Int)
    private var day: String
    private var timer: Timer?

    init(tracker: PresenceTracker) {
        self.source = { tracker.liveSeconds() }
        let now = tracker.liveSeconds()
        self.day = now.day
        self.seconds = now.seconds
    }

    init(source: @escaping () -> (day: String, seconds: Int)) {
        self.source = source
        let now = source()
        self.day = now.day
        self.seconds = now.seconds
    }

    func start() {
        timer?.invalidate()
        day = ""   // fresh open: resync to the real value
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        let now = source()
        if now.day == day {
            seconds = max(seconds, now.seconds)
        } else {
            day = now.day
            seconds = now.seconds
        }
    }

    deinit { timer?.invalidate() }
}
