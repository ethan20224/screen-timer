import Foundation

/// What the copy button shows: `isCopied` holds the tick for `restDelay`, and `pulse` counts copies so a
/// view can fire the glow once per copy even when two copies land inside the same window.
@MainActor
final class CopyFeedback: ObservableObject {
    static let restDelay: Duration = .milliseconds(1700)

    @Published private(set) var isCopied = false
    @Published private(set) var pulse = 0

    private let schedule: (Duration, @escaping @MainActor () -> Void) -> Void
    /// Each copy owns the timer it started; an older timer finding a newer generation does nothing.
    private var generation = 0

    init(
        schedule: @escaping (Duration, @escaping @MainActor () -> Void) -> Void = { delay, work in
            Task { @MainActor in
                try? await Task.sleep(for: delay)
                work()
            }
        }
    ) {
        self.schedule = schedule
    }

    func didCopy() {
        generation += 1
        pulse += 1
        isCopied = true
        let mine = generation
        schedule(Self.restDelay) { [weak self] in
            guard let self, self.generation == mine else { return }
            self.isCopied = false
        }
    }
}
