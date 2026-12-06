import CoreGraphics
import Foundation

/// Where the copy glow lives and how it moves. All pure, so the numbers are pinned by tests.
enum CopyGlowGeometry {
    /// The glow window is this much larger than the panel on every side, so the light can fall outside it.
    static let margin: CGFloat = 40
    static let duration: TimeInterval = 1.6
    /// The glow never reaches full strength: the envelope below peaks at 1, the view scales it by this.
    static let peakBrightness: Double = 0.875
    /// Length of the wavefront's trailing tail. The front has to travel this much past the far corner
    /// before the last of the light has left the panel.
    static let bandLength: CGFloat = 230

    static func windowFrame(forPanel panel: CGRect) -> CGRect {
        panel.insetBy(dx: -margin, dy: -margin)
    }

    /// The button centre (panel coordinates, top-left origin) in the glow window's own coordinates.
    static func rippleOrigin(buttonCenter: CGPoint) -> CGPoint {
        CGPoint(x: buttonCenter.x + margin, y: buttonCenter.y + margin)
    }

    static func progress(elapsed: TimeInterval) -> Double {
        min(max(elapsed / duration, 0), 1)
    }

    /// How far the front must travel: from the button to the panel's farthest corner, plus the tail.
    /// Scaling to the panel keeps the ripple on the edge for the whole second at any panel size.
    static func reach(panelSize: CGSize, origin: CGPoint) -> CGFloat {
        let panel = CGRect(x: margin, y: margin, width: panelSize.width, height: panelSize.height)
        let corners = [
            CGPoint(x: panel.minX, y: panel.minY), CGPoint(x: panel.maxX, y: panel.minY),
            CGPoint(x: panel.minX, y: panel.maxY), CGPoint(x: panel.maxX, y: panel.maxY),
        ]
        let farthest = corners.map { hypot($0.x - origin.x, $0.y - origin.y) }.max() ?? 0
        return farthest + bandLength
    }

    /// Ease-in-out (sine): the front leaves the button gently, glides, and slows into the far corner. A fast
    /// ease-out put a third of the travel into the first tenth of a second, which read as a flash.
    static func bandRadius(progress p: Double, reach: CGFloat) -> CGFloat {
        let t = min(max(p, 0), 1)
        return reach * CGFloat(0.5 - 0.5 * cos(Double.pi * t))
    }

    private static func smoothstep(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// Eases in over the first 30% (about half a second), holds to 50%, then eases out over the last half.
    /// Smooth at both ends, with one rise and one fall, so it never reads as a blink.
    static func rippleOpacity(progress p: Double) -> Double {
        switch p {
        case ..<0: return 0
        case ..<0.3: return smoothstep(p / 0.3)
        case ..<0.5: return 1
        case ..<1: return smoothstep((1 - p) / 0.5)
        default: return 0
        }
    }

    /// Reduce Motion: the whole ring breathes in and out, just as gently.
    static func fadeOpacity(progress p: Double) -> Double {
        switch p {
        case ..<0: return 0
        case ..<0.35: return 0.9 * smoothstep(p / 0.35)
        case ..<1: return 0.9 * smoothstep((1 - p) / 0.65)
        default: return 0
        }
    }
}
