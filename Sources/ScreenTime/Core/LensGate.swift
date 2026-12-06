import CoreGraphics

/// Decides whether the hover lens may appear. Scrolling slides cells under a still cursor and fires
/// hover on each of them, so after any scroll the lens stays off until the cursor itself moves.
///
/// Driven by scroll *offset* ticks rather than scroll-phase callbacks: the offset changes for every
/// kind of scroll, and each tick re-anchors on the cursor, so no "scroll ended" signal is needed.
struct LensGate: Equatable {
    /// Points the cursor must travel after the last scroll tick before it counts as deliberate movement.
    static let moveThreshold: CGFloat = 4
    /// Slack around the hovered day so border pixels don't flicker the lens.
    static let dismissTolerance: CGFloat = 2
    /// Offset changes smaller than this are layout noise, not a scroll.
    static let scrollThreshold: CGFloat = 0.5

    private(set) var isSuppressed = false
    private var anchor: CGPoint = .zero

    var allowsLens: Bool { !isSuppressed }

    /// Cursor-position check that does not depend on SwiftUI delivering a hover-exit: SwiftUI can drop
    /// that event (cursor leaves the panel quickly, cells are recycled), which would leave the lens stuck.
    static func shouldDismiss(lensVisible: Bool, pointer: CGPoint, hoveredFrame: CGRect) -> Bool {
        lensVisible && !hoveredFrame.insetBy(dx: -dismissTolerance, dy: -dismissTolerance).contains(pointer)
    }

    static func isScrollMovement(from old: CGFloat, to new: CGFloat) -> Bool {
        abs(new - old) > scrollThreshold
    }

    /// A scroll tick only has a lens to hide while a day is hovered, or a lens is up or still fading out.
    /// Every other tick would start an animation transaction and a fade-out task for nothing.
    static func scrollHasLensToHide(isHovering: Bool, lensVisible: Bool, lensPresent: Bool) -> Bool {
        isHovering || lensVisible || lensPresent
    }

    /// Call on every scroll tick.
    mutating func scrolled(cursor: CGPoint) {
        isSuppressed = true
        anchor = cursor
    }

    /// Returns true when this movement just lifted the suppression.
    @discardableResult
    mutating func cursorMoved(to cursor: CGPoint) -> Bool {
        guard isSuppressed else { return false }
        guard hypot(cursor.x - anchor.x, cursor.y - anchor.y) > Self.moveThreshold else { return false }
        isSuppressed = false
        return true
    }
}
