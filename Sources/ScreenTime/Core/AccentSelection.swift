import Foundation

enum AccentSlot: Equatable {
    case from
    case to
}

/// The user's accent: one color, or two that the heatmap blends between. `end == nil` means solid.
struct AccentPair: Equatable {
    var start: String
    var end: String?
}

/// Swatch-tap rules, kept free of SwiftUI so they can be tested.
enum AccentSelection {
    static func same(_ a: String, _ b: String) -> Bool {
        a.caseInsensitiveCompare(b) == .orderedSame
    }

    /// Solid mode: a tap replaces the accent. Fuse mode: a tap fills the active slot and the
    /// slot advances From -> To, so two taps build a gradient. Picking the same color for both
    /// ends is meaningless, so it collapses back to solid and keeps waiting for a second color.
    static func tap(
        _ hex: String,
        slot: AccentSlot,
        fusing: Bool,
        current: AccentPair
    ) -> (pair: AccentPair, nextSlot: AccentSlot) {
        guard fusing else {
            return (AccentPair(start: hex, end: nil), .from)
        }

        var pair = current
        switch slot {
        case .from:
            pair.start = hex
        case .to:
            pair.end = hex
        }

        if let end = pair.end, same(end, pair.start) {
            pair.end = nil
            return (pair, .to)
        }
        return (pair, slot == .from ? .to : .from)
    }

    static func isSelected(_ hex: String, in pair: AccentPair) -> Bool {
        same(hex, pair.start) || pair.end.map { same(hex, $0) } == true
    }
}
