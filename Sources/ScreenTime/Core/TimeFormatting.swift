enum TimeFormatting {
    static func format(seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        return "\(hours)h \(minutes)m"
    }

    /// Seconds part of a running total, e.g. ":05".
    static func secondsSuffix(seconds: Int) -> String {
        String(format: ":%02d", seconds % 60)
    }

    /// Short form for tight spaces such as calendar cells. Empty for zero.
    static func compact(seconds: Int) -> String {
        guard seconds > 0 else { return "" }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours == 0 {
            return minutes == 0 ? "<1m" : "\(minutes)m"
        }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
    }
}
