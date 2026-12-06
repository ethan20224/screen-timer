import Foundation

struct DayCell: Equatable {
    let key: String
    let date: Date
    let dayNumber: Int
    let seconds: Int
    let isToday: Bool
    let isFuture: Bool
}

struct MonthSection: Identifiable, Equatable {
    let id: String
    let year: Int
    let month: Int
    let title: String
    let totalSeconds: Int
    let activeDays: Int
    let averageSeconds: Int
    /// Monday-first rows of seven slots; nil pads days outside the month.
    let rows: [[DayCell?]]
}

enum HistoryLayout {
    static var defaultCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        return calendar
    }

    static func key(year: Int, month: Int, day: Int) -> String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func allTimeSeconds(days: [String: Int]) -> Int {
        days.reduce(0) { total, entry in
            parse(entry.key) == nil ? total : total + entry.value
        }
    }

    /// Month sections newest first, spanning the earliest recorded month through
    /// the current month. Months in between with no data are still included.
    static func months(days: [String: Int], today: Date, calendar: Calendar = defaultCalendar) -> [MonthSection] {
        let todayParts = calendar.dateComponents([.year, .month, .day], from: today)
        guard let todayYear = todayParts.year, let todayMonth = todayParts.month, let todayDay = todayParts.day else {
            return []
        }
        let todayIndex = monthIndex(todayYear, todayMonth)
        var firstIndex = todayIndex
        var lastIndex = todayIndex
        for entry in days {
            guard let parts = parse(entry.key) else { continue }
            let index = monthIndex(parts.year, parts.month)
            firstIndex = min(firstIndex, index)
            lastIndex = max(lastIndex, index)
        }
        let todayKey = key(year: todayYear, month: todayMonth, day: todayDay)
        let titleFormatter = DateFormatter()
        titleFormatter.calendar = calendar
        titleFormatter.timeZone = calendar.timeZone
        titleFormatter.locale = calendar.locale ?? Locale(identifier: "en_US")
        titleFormatter.setLocalizedDateFormatFromTemplate("LLLL yyyy")

        var sections: [MonthSection] = []
        for index in stride(from: lastIndex, through: firstIndex, by: -1) {
            let year = index / 12
            let month = index % 12 + 1
            guard let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
                  let dayRange = calendar.range(of: .day, in: .month, for: firstOfMonth) else { continue }
            let weekday = calendar.component(.weekday, from: firstOfMonth) // 1 = Sunday
            let leadingBlanks = (weekday - calendar.firstWeekday + 7) % 7

            var slots: [DayCell?] = Array(repeating: nil, count: leadingBlanks)
            var total = 0
            var active = 0
            for day in dayRange {
                guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else { continue }
                let cellKey = key(year: year, month: month, day: day)
                let seconds = days[cellKey] ?? 0
                total += seconds
                if seconds > 0 { active += 1 }
                slots.append(DayCell(
                    key: cellKey,
                    date: date,
                    dayNumber: day,
                    seconds: seconds,
                    isToday: cellKey == todayKey,
                    isFuture: cellKey > todayKey
                ))
            }
            while slots.count % 7 != 0 { slots.append(nil) }
            let rows = stride(from: 0, to: slots.count, by: 7).map { Array(slots[$0..<$0 + 7]) }

            sections.append(MonthSection(
                id: String(format: "%04d-%02d", year, month),
                year: year,
                month: month,
                title: titleFormatter.string(from: firstOfMonth),
                totalSeconds: total,
                activeDays: active,
                averageSeconds: active == 0 ? 0 : total / active,
                rows: rows
            ))
        }
        return sections
    }

    /// The month nearest the top of the calendar among the ids currently on screen. Sections run newest
    /// first, so the lowest index is the highest on screen; ids that are not months are ignored.
    static func topmostMonthID(visible: [String], in sections: [MonthSection]) -> String? {
        let order = sections.map(\.id)
        return visible
            .compactMap { id in order.firstIndex(of: id).map { (id, $0) } }
            .min { $0.1 < $1.1 }?
            .0
    }

    private static func monthIndex(_ year: Int, _ month: Int) -> Int {
        year * 12 + (month - 1)
    }

    /// Parses a strict `yyyy-MM-dd` key; nil for anything else, including impossible dates.
    private static func parse(_ key: String) -> (year: Int, month: Int, day: Int)? {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              calendar.component(.day, from: date) == day else { return nil }
        return (year, month, day)
    }
}
