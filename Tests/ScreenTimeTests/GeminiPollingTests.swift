import Foundation
import XCTest
@testable import ScreenTime

final class GeminiPollingTests: XCTestCase {
    @MainActor
    func test_trackerSkipsPollsWhileUserIsAway() async throws {
        let defaults = UserDefaults(suiteName: "GeminiPollingTests.\(UUID().uuidString)")!
        let now = Date(timeIntervalSince1970: 1_796_535_000)
        let fresh = GeminiUsageSnapshot(
            fiveHour: GeminiBucket(id: "gemini-5h", remainingFraction: 0.5, resetTime: now.addingTimeInterval(3600)),
            weekly: GeminiBucket(id: "gemini-weekly", remainingFraction: 0.5, resetTime: now.addingTimeInterval(86400)),
            modelsSummary: "Gemini 4 Neon",
            fetchedAt: now
        )
        let fetcher = CountingFetcher(snapshot: fresh)
        var idle: TimeInterval = 600
        let tracker = GeminiUsageTracker(
            fetcher: fetcher,
            defaults: defaults,
            pollIntervalSeconds: 0.02,
            clock: { now },
            idleSecondsProvider: { idle },
            initialSnapshot: fresh
        )

        tracker.startLivePolling()
        try await Task.sleep(for: .milliseconds(200))
        let whileAway = await fetcher.count
        XCTAssertEqual(whileAway, 0, "no agy calls while the user is away")

        idle = 0
        try await Task.sleep(for: .milliseconds(200))
        tracker.stopLivePolling()
        let whilePresent = await fetcher.count
        XCTAssertGreaterThan(whilePresent, 0, "polling resumes when the user is back")
    }
}

private actor CountingFetcher: GeminiUsageFetching {
    let snapshot: GeminiUsageSnapshot
    private(set) var count = 0

    init(snapshot: GeminiUsageSnapshot) {
        self.snapshot = snapshot
    }

    func fetchUsage() async throws -> GeminiUsageSnapshot {
        count += 1
        return snapshot
    }
}
