import CoreGraphics
import Foundation

/// What the hover bubble says about a day: one short line, plus an optional chip comparing the day with
/// its month's average.
struct DayLensText: Equatable {
    let label: String
    let delta: String?

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE d")
        return formatter
    }()

    static func make(for cell: DayCell, in month: MonthSection?) -> DayLensText {
        let day = cell.isToday ? "Today" : dayFormatter.string(from: cell.date)
        guard cell.seconds > 0 else { return DayLensText(label: "\(day) · No time tracked", delta: nil) }
        let label = "\(day) · \(TimeFormatting.format(seconds: cell.seconds))"
        guard let month, month.activeDays >= 2, month.averageSeconds > 0 else { return DayLensText(label: label, delta: nil) }
        let change = Int((Double(cell.seconds - month.averageSeconds) / Double(month.averageSeconds) * 100).rounded())
        let sign = change > 0 ? "+" : (change < 0 ? "−" : "")
        return DayLensText(label: label, delta: "\(sign)\(abs(change))%")
    }
}

/// Where the hover bubble sits: just above the cursor with its tail pointing at it, or just below when the
/// top edge leaves no room. The tail is kept on the bubble even when the bubble is held inside the viewport.
struct LensPlacement: Equatable {
    var origin: CGPoint
    var above: Bool
    /// Where along the bubble's width the tail points, 0...1.
    var tailFraction: CGFloat

    /// Space between the tail tip and the cursor when above.
    static let clearance: CGFloat = 12
    /// Distance from the cursor to the bubble's top edge when below, clearing the arrow cursor's tail.
    static let belowOffset: CGFloat = 24

    static func make(pointer: CGPoint, size: CGSize, viewportWidth: CGFloat) -> LensPlacement {
        let above = pointer.y - clearance - size.height >= 0
        let y = above ? pointer.y - clearance - size.height : pointer.y + belowOffset
        let x = min(max(pointer.x - size.width / 2, 0), max(viewportWidth - size.width, 0))
        let fraction = size.width > 0 ? min(max((pointer.x - x) / size.width, 0.1), 0.9) : 0.5
        return LensPlacement(origin: CGPoint(x: x, y: y), above: above, tailFraction: fraction)
    }
}
