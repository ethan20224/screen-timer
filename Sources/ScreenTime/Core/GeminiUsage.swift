import Foundation

enum GeminiEnergyTone: String, Equatable, Sendable {
    /// 0%–59% used: calm electric blue shifting to luminous cyan.
    case calm
    /// 60%–79% used: sunlit gold shifting to warm rose-peach.
    case warm
    /// 80%–100% used (or weekly limit reached): vivid coral shifting to luminous pink.
    case critical
}

struct GeminiBucket: Equatable, Codable, Sendable {
    let id: String
    let remainingFraction: Double
    let resetTime: Date?
    let isDisabled: Bool
    let description: String?

    init(
        id: String,
        remainingFraction: Double,
        resetTime: Date? = nil,
        isDisabled: Bool = false,
        description: String? = nil
    ) {
        self.id = id
        self.remainingFraction = Self.clamp(remainingFraction)
        self.resetTime = resetTime
        self.isDisabled = isDisabled
        self.description = description
    }

    var usedFraction: Double {
        Self.clamp(1.0 - remainingFraction)
    }

    /// Rounded whole percentage used (0...100).
    var usedPercent: Int {
        Int((usedFraction * 100.0).rounded())
    }

    /// Complementary whole percentage remaining (always sums with `usedPercent` to 100).
    var remainingPercent: Int {
        100 - usedPercent
    }

    /// Exact 1-decimal percentage used, keeping `exactUsed + exactRemaining == 100.0`.
    var exactUsedTenths: Int {
        Int((usedFraction * 1000.0).rounded())
    }

    var exactUsedText: String {
        Self.formatTenths(exactUsedTenths)
    }

    var exactRemainingText: String {
        Self.formatTenths(1000 - exactUsedTenths)
    }

    func displayFraction(showsRemaining: Bool) -> Double {
        showsRemaining ? remainingFraction : usedFraction
    }

    func displayPercent(showsRemaining: Bool) -> Int {
        showsRemaining ? remainingPercent : usedPercent
    }

    /// True when the bucket has no active consumption window yet.
    var isFreshUnused: Bool {
        !isDisabled && usedFraction <= 0.0005 && resetTime == nil
    }

    /// Urgency tone always follows true consumption regardless of Used vs. Remaining display mode.
    var tone: GeminiEnergyTone {
        if isDisabled || usedFraction >= 0.80 {
            return .critical
        }
        if usedFraction >= 0.60 {
            return .warm
        }
        return .calm
    }

    private static func clamp(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(1.0, max(0.0, value))
    }

    private static func formatTenths(_ tenths: Int) -> String {
        let clamped = min(1000, max(0, tenths))
        let whole = clamped / 10
        let frac = clamped % 10
        return "\(whole).\(frac)%"
    }
}

struct GeminiUsageSnapshot: Equatable, Codable, Sendable {
    let fiveHour: GeminiBucket
    let weekly: GeminiBucket
    let modelsSummary: String
    let fetchedAt: Date

    /// Dominant tone for the card's atmospheric edge light: respects whichever limit is tighter.
    var dominantTone: GeminiEnergyTone {
        if weekly.tone == .critical || fiveHour.tone == .critical {
            return .critical
        }
        if weekly.tone == .warm || fiveHour.tone == .warm {
            return .warm
        }
        return .calm
    }

    /// True when the weekly limit is exhausted and Antigravity has paused the 5-hour window.
    var isWeeklyExhausted: Bool {
        weekly.remainingFraction <= 0.0005 || fiveHour.isDisabled
    }
}

enum GeminiUsageError: Error, Equatable, Sendable {
    case cliNotFound
    case notSignedIn
    case timedOut
    case processFailed(String)
    case invalidOutput
    case noGeminiData

    var userMessage: String {
        switch self {
        case .cliNotFound:
            return "Antigravity isn't installed on this Mac"
        case .notSignedIn:
            return "Sign in to Antigravity to see Gemini limits"
        case .timedOut:
            return "Antigravity didn't respond in time"
        case .processFailed:
            return "Couldn't reach Antigravity right now"
        case .invalidOutput, .noGeminiData:
            return "Couldn't read Gemini usage data"
        }
    }
}

enum GeminiUsageParser {
    private struct Envelope: Decodable {
        let status: String?
        let error: String?
        let command: CommandPayload?
    }

    private struct CommandPayload: Decodable {
        let name: String?
        let data: UsagePayload?
    }

    private struct UsagePayload: Decodable {
        let groups: [GroupPayload]?
    }

    private struct GroupPayload: Decodable {
        let name: String
        let description: String?
        let buckets: [BucketPayload]
    }

    private struct BucketPayload: Decodable {
        let id: String
        let name: String?
        let description: String?
        let window: String?
        let disabled: Bool?
        let remainingFraction: Double?
        let resetTime: String?

        enum CodingKeys: String, CodingKey {
            case id, name, description, window, disabled
            case remainingFraction = "remaining_fraction"
            case resetTime = "reset_time"
        }
    }

    static func parse(data: Data, fetchedAt: Date = Date()) throws -> GeminiUsageSnapshot {
        let trimmed = trimToJSONEnvelope(data)
        let decoder = JSONDecoder()
        guard let envelope = try? decoder.decode(Envelope.self, from: trimmed) else {
            throw GeminiUsageError.invalidOutput
        }

        if let status = envelope.status, status.uppercased() != "SUCCESS" {
            let detail = (envelope.error ?? "").lowercased()
            if detail.contains("auth") || detail.contains("login") || detail.contains("sign") || detail.contains("token") {
                throw GeminiUsageError.notSignedIn
            }
            throw GeminiUsageError.processFailed(envelope.error ?? status)
        }

        guard let groups = envelope.command?.data?.groups else {
            throw GeminiUsageError.noGeminiData
        }

        guard let geminiGroup = groups.first(where: { group in
            group.buckets.contains(where: { $0.id.lowercased().hasPrefix("gemini") })
                || group.name.localizedCaseInsensitiveContains("gemini")
        }) else {
            throw GeminiUsageError.noGeminiData
        }

        guard let fiveHourRaw = geminiGroup.buckets.first(where: {
            $0.window?.lowercased() == "5h" || $0.id.lowercased().contains("5h")
        }),
        let weeklyRaw = geminiGroup.buckets.first(where: {
            $0.window?.lowercased() == "weekly" || $0.id.lowercased().contains("weekly")
        }) else {
            throw GeminiUsageError.noGeminiData
        }

        let fiveHour = GeminiBucket(
            id: fiveHourRaw.id,
            remainingFraction: fiveHourRaw.remainingFraction ?? (fiveHourRaw.disabled == true ? 1.0 : 0.0),
            resetTime: parseISO8601(fiveHourRaw.resetTime),
            isDisabled: fiveHourRaw.disabled ?? false,
            description: fiveHourRaw.description
        )

        let weekly = GeminiBucket(
            id: weeklyRaw.id,
            remainingFraction: weeklyRaw.remainingFraction ?? 0.0,
            resetTime: parseISO8601(weeklyRaw.resetTime),
            isDisabled: weeklyRaw.disabled ?? false,
            description: weeklyRaw.description
        )

        let models = cleanModelsSummary(from: geminiGroup.description)

        return GeminiUsageSnapshot(
            fiveHour: fiveHour,
            weekly: weekly,
            modelsSummary: models,
            fetchedAt: fetchedAt
        )
    }

    static func cleanModelsSummary(from description: String?) -> String {
        guard let description else { return "Gemini models" }
        var text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "Models within this group:"
        if text.lowercased().hasPrefix(prefix.lowercased()) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.isEmpty ? "Gemini models" : text
    }

    static func parseISO8601(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if let date = try? Date(raw, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return date
        }
        return try? Date(raw, strategy: Date.ISO8601FormatStyle())
    }

    /// Strips any leading spinner/log noise before the first `{` in CLI stdout.
    private static func trimToJSONEnvelope(_ data: Data) -> Data {
        guard let start = data.firstIndex(of: UInt8(ascii: "{")) else {
            return data
        }
        return data[start...]
    }
}

enum GeminiResetFormatting {
    static func fiveHourCountdown(resetDate: Date?, now: Date) -> String? {
        guard let resetDate else { return nil }
        let interval = resetDate.timeIntervalSince(now)
        if interval <= 0 { return "Resetting…" }
        if interval < 60 { return "<1m" }
        let totalMinutes = Int(interval) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return "\(hours)h \(String(format: "%02d", minutes))m"
        }
        return "\(minutes)m"
    }

    static func weeklyCountdown(resetDate: Date?, now: Date) -> String? {
        guard let resetDate else { return nil }
        let interval = resetDate.timeIntervalSince(now)
        if interval <= 0 { return "Resetting…" }
        if interval < 60 { return "<1m" }
        let totalMinutes = Int(interval) / 60
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60
        if days > 0 {
            return hours > 0 ? "\(days)d \(hours)h" : "\(days)d"
        }
        if hours > 0 {
            return "\(hours)h \(String(format: "%02d", minutes))m"
        }
        return "\(minutes)m"
    }

    static func fiveHourClock(
        resetDate: Date?,
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String? {
        guard let resetDate else { return nil }
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.locale = locale
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: resetDate)
    }

    static func weeklyClock(
        resetDate: Date?,
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String? {
        guard let resetDate else { return nil }
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("EEE j:mm")
        return formatter.string(from: resetDate)
    }

    static func fullResetDetail(
        resetDate: Date?,
        now: Date,
        calendar: Calendar = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String? {
        guard let resetDate else { return nil }
        var cal = calendar
        cal.timeZone = timeZone
        let clock = fiveHourClock(resetDate: resetDate, timeZone: timeZone, locale: locale) ?? ""
        if cal.isDate(resetDate, inSameDayAs: now) {
            return "Resets today at \(clock)"
        }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(resetDate, inSameDayAs: tomorrow) {
            return "Resets tomorrow at \(clock)"
        }
        let dayFormatter = DateFormatter()
        dayFormatter.timeZone = timeZone
        dayFormatter.locale = locale
        dayFormatter.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return "Resets \(dayFormatter.string(from: resetDate)) at \(clock)"
    }

    static func updatedAgo(fetchedAt: Date, now: Date) -> String {
        let elapsed = max(0, Int(now.timeIntervalSince(fetchedAt)))
        if elapsed < 5 { return "Just now" }
        if elapsed < 60 { return "\(elapsed)s ago" }
        let minutes = elapsed / 60
        if minutes < 60 { return "\(minutes)m ago" }
        return "\(minutes / 60)h ago"
    }
}
