import XCTest
@testable import ScreenTime

/// A fetcher that stays "in flight" until the test releases it.
private actor GatedFetcher: GeminiUsageFetching {
    private var calls = 0
    /// Every in-flight call waits here, so a broken de-duplication fails the assertions instead of hanging.
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var released = false
    let snapshot: GeminiUsageSnapshot

    init(snapshot: GeminiUsageSnapshot) { self.snapshot = snapshot }

    func fetchUsage() async throws -> GeminiUsageSnapshot {
        calls += 1
        if !released {
            await withCheckedContinuation { waiters.append($0) }
        }
        return snapshot
    }

    func release() {
        released = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }

    var callCount: Int { calls }
}

@MainActor
final class RefreshDedupTests: XCTestCase {
    private func makeSnapshot() -> GeminiUsageSnapshot {
        let now = Date(timeIntervalSince1970: 1_796_535_000)
        return GeminiUsageSnapshot(
            fiveHour: GeminiBucket(id: "gemini-5h", remainingFraction: 0.72, resetTime: now.addingTimeInterval(3600)),
            weekly: GeminiBucket(id: "gemini-weekly", remainingFraction: 0.90, resetTime: now.addingTimeInterval(86400 * 5)),
            modelsSummary: "Gemini 4 Neon",
            fetchedAt: now
        )
    }

    /// Characterisation of the guarantee the refresh button leans on: refreshing while a refresh runs neither
    /// starts another fetch nor keeps the refreshing state (and so the rim light) alive past the first one.
    func test_hammeringRefreshDuringOneFetchStartsNoSecondFetchAndEndsWithTheFirst() async {
        let suite = "RefreshDedupTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let fetcher = GatedFetcher(snapshot: makeSnapshot())
        let tracker = GeminiUsageTracker(fetcher: fetcher, defaults: defaults, pollIntervalSeconds: 60)

        let first = Task { await tracker.refreshNow() }
        for _ in 0..<200 where !tracker.isRefreshing { await Task.yield() }
        XCTAssertTrue(tracker.isRefreshing)

        let extras = (0..<5).map { _ in Task { await tracker.refreshNow() } }
        for _ in 0..<50 { await Task.yield() }
        let callsWhileRunning = await fetcher.callCount
        XCTAssertEqual(callsWhileRunning, 1, "extra refreshes must join the running one")
        XCTAssertTrue(tracker.isRefreshing)

        await fetcher.release()
        await first.value
        for extra in extras { await extra.value }

        XCTAssertFalse(tracker.isRefreshing, "the rim light must end with the first fetch")
        let callsAfter = await fetcher.callCount
        XCTAssertEqual(callsAfter, 1)
    }
}
