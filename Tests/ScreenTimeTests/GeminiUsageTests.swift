import Foundation
import XCTest
@testable import ScreenTime

final class GeminiUsageTests: XCTestCase {
    private static let samplePayload = """
    {"conversation_id":"","status":"SUCCESS","response":"Gemini Models\\tWeekly Limit Remaining\\t98%\\t2026-12-13T01:24:16Z","duration_seconds":0,"num_turns":0,"usage":{"input_tokens":0,"output_tokens":0,"thinking_tokens":0,"cache_read_tokens":0,"total_tokens":0},"command":{"name":"usage","data":{"description":"Quota summary","groups":[{"name":"Gemini Models","description":"Models within this group: Gemini 4 Neon, Gemini 4 Carbon, Gemini 4 Hydrogen, Orchestrator (Neon), Orchestrator (Carbon), Orchestrator (Argon)","buckets":[{"id":"gemini-weekly","name":"Weekly Limit Remaining","description":"You have used some of your weekly limit, it will fully refresh in 6 days, 19 hours.","window":"weekly","remaining_fraction":0.9819442629814148,"reset_time":"2026-12-13T01:24:16Z"},{"id":"gemini-5h","name":"Five Hour Limit Remaining","description":"You have used some of your 5-hour limit, it will fully refresh in 41 minutes.","window":"5h","remaining_fraction":0.9477769136428833,"reset_time":"2026-12-06T06:24:16Z"}]},{"name":"Claude and GPT models","description":"Models within this group: Claude Opus 5.5, Claude Sonnet 5.5","buckets":[{"id":"3p-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0,"reset_time":"2026-12-10T16:32:19Z"},{"id":"3p-5h","name":"Five Hour Limit Remaining","window":"5h","disabled":true,"remaining_fraction":1}]}]}}}
    """

    private static let weeklyExhaustedPayload = """
    {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","description":"Models within this group: Gemini 4 Neon","buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0,"reset_time":"2026-12-10T16:32:19Z"},{"id":"gemini-5h","window":"5h","disabled":true,"remaining_fraction":1}]}]}}}
    """

    func test_parserExtractsOnlyGeminiBucketsAndModelsSummary() throws {
        let now = Date(timeIntervalSince1970: 1_796_535_000)
        let snapshot = try GeminiUsageParser.parse(data: Data(Self.samplePayload.utf8), fetchedAt: now)

        XCTAssertEqual(snapshot.fiveHour.id, "gemini-5h")
        XCTAssertEqual(snapshot.weekly.id, "gemini-weekly")
        XCTAssertEqual(snapshot.fiveHour.usedPercent, 5)
        XCTAssertEqual(snapshot.fiveHour.remainingPercent, 95)
        XCTAssertEqual(snapshot.fiveHour.exactUsedText, "5.2%")
        XCTAssertEqual(snapshot.fiveHour.exactRemainingText, "94.8%")
        XCTAssertEqual(snapshot.weekly.usedPercent, 2)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 98)
        XCTAssertEqual(snapshot.weekly.exactUsedText, "1.8%")
        XCTAssertEqual(snapshot.weekly.exactRemainingText, "98.2%")
        XCTAssertFalse(snapshot.fiveHour.isDisabled)
        XCTAssertFalse(snapshot.isWeeklyExhausted)
        XCTAssertEqual(
            snapshot.modelsSummary,
            "Gemini 4 Neon, Gemini 4 Carbon, Gemini 4 Hydrogen, Orchestrator (Neon), Orchestrator (Carbon), Orchestrator (Argon)"
        )
        XCTAssertNotNil(snapshot.fiveHour.resetTime)
        XCTAssertNotNil(snapshot.weekly.resetTime)
    }

    func test_parserHandlesWeeklyExhaustedWithDisabledFiveHourWindow() throws {
        let snapshot = try GeminiUsageParser.parse(data: Data(Self.weeklyExhaustedPayload.utf8))
        XCTAssertTrue(snapshot.isWeeklyExhausted)
        XCTAssertTrue(snapshot.fiveHour.isDisabled)
        XCTAssertEqual(snapshot.fiveHour.tone, .critical)
        XCTAssertEqual(snapshot.weekly.tone, .critical)
        XCTAssertEqual(snapshot.dominantTone, .critical)
        XCTAssertEqual(snapshot.weekly.usedPercent, 100)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 0)
    }

    func test_parserTrimsLeadingSpinnerNoiseBeforeJSON() throws {
        let noisy = "\r⠋ Fetching usage...\n" + Self.samplePayload
        let snapshot = try GeminiUsageParser.parse(data: Data(noisy.utf8))
        XCTAssertEqual(snapshot.fiveHour.id, "gemini-5h")
    }

    func test_usedAndRemainingPercentagesAlwaysSumTo100() {
        for i in 0...1000 {
            let bucket = GeminiBucket(id: "gemini-5h", remainingFraction: Double(i) / 1000.0)
            XCTAssertEqual(bucket.usedPercent + bucket.remainingPercent, 100)
        }
    }

    func test_energyToneFollowsTrueUsageThresholds() {
        XCTAssertEqual(GeminiBucket(id: "b", remainingFraction: 0.45).tone, .calm)     // 55% used
        XCTAssertEqual(GeminiBucket(id: "b", remainingFraction: 0.40).tone, .warm)     // 60% used
        XCTAssertEqual(GeminiBucket(id: "b", remainingFraction: 0.21).tone, .warm)     // 79% used
        XCTAssertEqual(GeminiBucket(id: "b", remainingFraction: 0.20).tone, .critical) // 80% used
        XCTAssertEqual(GeminiBucket(id: "b", remainingFraction: 1.0, isDisabled: true).tone, .critical)
    }

    func test_countdownFormattingCoversMinutesHoursDaysAndElapsed() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        XCTAssertEqual(GeminiResetFormatting.fiveHourCountdown(resetDate: now.addingTimeInterval(-5), now: now), "Resetting…")
        XCTAssertEqual(GeminiResetFormatting.fiveHourCountdown(resetDate: now.addingTimeInterval(30), now: now), "<1m")
        XCTAssertEqual(GeminiResetFormatting.fiveHourCountdown(resetDate: now.addingTimeInterval(41 * 60 + 20), now: now), "41m")
        XCTAssertEqual(GeminiResetFormatting.fiveHourCountdown(resetDate: now.addingTimeInterval(3 * 3600 + 5 * 60), now: now), "3h 05m")

        XCTAssertEqual(GeminiResetFormatting.weeklyCountdown(resetDate: now.addingTimeInterval(6 * 86400 + 19 * 3600), now: now), "6d 19h")
        XCTAssertEqual(GeminiResetFormatting.weeklyCountdown(resetDate: now.addingTimeInterval(2 * 86400), now: now), "2d")
        XCTAssertEqual(GeminiResetFormatting.weeklyCountdown(resetDate: now.addingTimeInterval(4 * 3600 + 12 * 60), now: now), "4h 12m")

        XCTAssertEqual(GeminiResetFormatting.updatedAgo(fetchedAt: now.addingTimeInterval(-2), now: now), "Just now")
        XCTAssertEqual(GeminiResetFormatting.updatedAgo(fetchedAt: now.addingTimeInterval(-18), now: now), "18s ago")
        XCTAssertEqual(GeminiResetFormatting.updatedAgo(fetchedAt: now.addingTimeInterval(-125), now: now), "2m ago")
    }

    func test_executableResolutionFindsHomeLocalBinFirst() {
        let resolved = AgyCLIUsageFetcher.resolveExecutable(
            homeDirectory: "/Users/test",
            environmentPath: "/usr/bin:/bin",
            isExecutable: { $0 == "/Users/test/.local/bin/agy" }
        )
        XCTAssertEqual(resolved, "/Users/test/.local/bin/agy")

        let missing = AgyCLIUsageFetcher.resolveExecutable(
            homeDirectory: "/Users/test",
            environmentPath: "/usr/bin:/bin",
            isExecutable: { _ in false }
        )
        XCTAssertNil(missing)
    }

    func test_sanitizedEnvironmentDropsStaleProxiesAndSessionVars() {
        let env = AgyCLIUsageFetcher.sanitizedEnvironment(
            from: [
                "USER": "ethan",
                "TMPDIR": "/tmp/test",
                "HTTPS_PROXY": "http://127.0.0.1:51478",
                "https_proxy": "http://127.0.0.1:51478",
                "SSL_CERT_FILE": "/tmp/dead_cert.pem",
                "ANTIGRAVITY_LS_ADDRESS": "localhost:49422",
                "ANTIGRAVITY_AGENT": "1",
            ],
            homeDirectory: "/Users/ethan"
        )
        XCTAssertEqual(env["HOME"], "/Users/ethan")
        XCTAssertEqual(env["USER"], "ethan")
        XCTAssertEqual(env["TMPDIR"], "/tmp/test")
        XCTAssertTrue(env["PATH"]?.contains("/Users/ethan/.local/bin") == true)
        XCTAssertNil(env["HTTPS_PROXY"])
        XCTAssertNil(env["https_proxy"])
        XCTAssertNil(env["SSL_CERT_FILE"])
        XCTAssertNil(env["ANTIGRAVITY_LS_ADDRESS"])
        XCTAssertNil(env["ANTIGRAVITY_AGENT"])
    }

    @MainActor
    func test_trackerCachesSuccessAndKeepsCachedSnapshotOnError() async {
        let suiteName = "GeminiUsageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let now = Date(timeIntervalSince1970: 1_796_535_000)
        let first = GeminiUsageSnapshot(
            fiveHour: GeminiBucket(id: "gemini-5h", remainingFraction: 0.72, resetTime: now.addingTimeInterval(3600)),
            weekly: GeminiBucket(id: "gemini-weekly", remainingFraction: 0.90, resetTime: now.addingTimeInterval(86400 * 5)),
            modelsSummary: "Gemini 4 Neon",
            fetchedAt: now
        )

        let mock = SequenceFetcher(results: [.success(first), .failure(GeminiUsageError.timedOut)])
        let tracker = GeminiUsageTracker(fetcher: mock, defaults: defaults, pollIntervalSeconds: 60)

        await tracker.refreshNow()
        XCTAssertEqual(tracker.snapshot, first)
        XCTAssertNil(tracker.errorMessage)
        XCTAssertFalse(tracker.isRefreshing)

        // Second refresh fails: keeps last known snapshot visible while surfacing error message.
        await tracker.refreshNow()
        XCTAssertEqual(tracker.snapshot, first)
        XCTAssertEqual(tracker.errorMessage, GeminiUsageError.timedOut.userMessage)
        XCTAssertFalse(tracker.isRefreshing)

        // Fresh tracker restores cached snapshot immediately from UserDefaults.
        let restored = GeminiUsageTracker(fetcher: mock, defaults: defaults)
        XCTAssertEqual(restored.snapshot, first)
    }
}

private actor SequenceFetcher: GeminiUsageFetching {
    private var results: [Result<GeminiUsageSnapshot, Error>]

    init(results: [Result<GeminiUsageSnapshot, Error>]) {
        self.results = results
    }

    func fetchUsage() async throws -> GeminiUsageSnapshot {
        let next = results.isEmpty ? .failure(GeminiUsageError.noGeminiData) : results.removeFirst()
        return try next.get()
    }
}
