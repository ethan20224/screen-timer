import AppKit
import Foundation

/// Owns live Antigravity Gemini quota state, caching, and 30-second active polling.
/// Polling runs only while the popover is visible so no background work runs while closed,
/// and pauses while the user is away even if the popover was left open.
@MainActor
final class GeminiUsageTracker: ObservableObject {
    @Published private(set) var snapshot: GeminiUsageSnapshot?
    @Published private(set) var isRefreshing = false
    @Published private(set) var errorMessage: String?

    private let fetcher: any GeminiUsageFetching
    private let defaults: UserDefaults
    private let pollIntervalSeconds: TimeInterval
    private let minFreshIntervalOnOpen: TimeInterval
    private let clock: @Sendable () -> Date
    private let idleSecondsProvider: () -> TimeInterval
    private let idleThresholdSeconds: TimeInterval

    private var pollTask: Task<Void, Never>?
    private var activeRefreshTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?
    private var isPolling = false

    private static let cacheKey = "geminiUsageCachedSnapshotV1"

    init(
        fetcher: any GeminiUsageFetching = AgyCLIUsageFetcher(),
        defaults: UserDefaults = .standard,
        pollIntervalSeconds: TimeInterval = 30,
        minFreshIntervalOnOpen: TimeInterval = 15,
        clock: @escaping @Sendable () -> Date = Date.init,
        idleThresholdSeconds: TimeInterval = 120,
        idleSecondsProvider: @escaping () -> TimeInterval = {
            min(
                CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseUp),
                CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyUp)
            )
        },
        initialSnapshot: GeminiUsageSnapshot? = nil
    ) {
        self.fetcher = fetcher
        self.defaults = defaults
        self.pollIntervalSeconds = pollIntervalSeconds
        self.minFreshIntervalOnOpen = minFreshIntervalOnOpen
        self.clock = clock
        self.idleThresholdSeconds = idleThresholdSeconds
        self.idleSecondsProvider = idleSecondsProvider
        self.snapshot = initialSnapshot ?? Self.loadCached(from: defaults)
    }

    func startLivePolling() {
        guard !isPolling else { return }
        isPolling = true
        installWakeObserver()

        let shouldFetchNow: Bool
        if let snapshot {
            shouldFetchNow = clock().timeIntervalSince(snapshot.fetchedAt) >= minFreshIntervalOnOpen
        } else {
            shouldFetchNow = true
        }

        pollTask?.cancel()
        pollTask = Task { [weak self] in
            guard let self else { return }
            if shouldFetchNow {
                await self.refreshNow()
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(self.pollIntervalSeconds))
                guard !Task.isCancelled else { break }
                guard self.isUserPresent else { continue }
                await self.refreshNow()
            }
        }
    }

    func stopLivePolling() {
        isPolling = false
        pollTask?.cancel()
        pollTask = nil
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
    }

    /// Each `agy` call costs a few seconds of CPU; nobody is reading the card while away from the Mac.
    var isUserPresent: Bool {
        idleSecondsProvider() < idleThresholdSeconds
    }

    func triggerManualRefresh() {
        Task { [weak self] in
            await self?.refreshNow()
        }
    }

    func refreshNow() async {
        if let existing = activeRefreshTask {
            await existing.value
            return
        }

        isRefreshing = true
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let latest = try await self.fetcher.fetchUsage()
                self.snapshot = latest
                self.errorMessage = nil
                Self.saveCached(latest, to: self.defaults)
            } catch let error as GeminiUsageError {
                self.errorMessage = error.userMessage
            } catch is CancellationError {
                // Closing the popover mid-fetch shouldn't surface an error message.
            } catch {
                self.errorMessage = GeminiUsageError.processFailed(error.localizedDescription).userMessage
            }
            self.isRefreshing = false
            self.activeRefreshTask = nil
        }
        activeRefreshTask = task
        await task.value
    }

    private func installWakeObserver() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isPolling else { return }
                await self.refreshNow()
            }
        }
    }

    private static func loadCached(from defaults: UserDefaults) -> GeminiUsageSnapshot? {
        guard let data = defaults.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode(GeminiUsageSnapshot.self, from: data)
    }

    private static func saveCached(_ snapshot: GeminiUsageSnapshot, to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: cacheKey)
        }
    }
}
