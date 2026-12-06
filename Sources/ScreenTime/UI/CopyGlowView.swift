import SwiftUI

/// The light around the panel edge: a soft ring in the accent with a thin brighter core, revealed by a
/// wavefront that leaves the copy button and runs round the edge. Lives in the glow window, so the
/// ring's soft half falls outside the panel.
struct CopyGlowView: View {
    let startDate: Date
    let panelSize: CGSize
    /// Button centre in this view's own coordinates (top-left origin).
    let origin: CGPoint
    let accent: Color
    let accentEnd: Color?
    let reduceMotion: Bool

    private var windowSize: CGSize {
        CGSize(width: panelSize.width + CopyGlowGeometry.margin * 2, height: panelSize.height + CopyGlowGeometry.margin * 2)
    }

    private var ringShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DesignTokens.Radius.panel + 4, style: .continuous)
    }

    private var softGradient: LinearGradient {
        LinearGradient(colors: [accent, accentEnd ?? accent], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var coreGradient: LinearGradient {
        LinearGradient(
            colors: [accent.mix(with: .white, by: 0.6, in: .perceptual), (accentEnd ?? accent).mix(with: .white, by: 0.6, in: .perceptual)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        TimelineView(.animation) { context in
            let p = CopyGlowGeometry.progress(elapsed: context.date.timeIntervalSince(startDate))
            ring
                .mask { wavefront(progress: p) }
                .opacity((reduceMotion ? CopyGlowGeometry.fadeOpacity(progress: p) : CopyGlowGeometry.rippleOpacity(progress: p)) * CopyGlowGeometry.peakBrightness)
        }
        .frame(width: windowSize.width, height: windowSize.height)
        .allowsHitTesting(false)
    }

    private var ring: some View {
        ZStack {
            ringShape.strokeBorder(softGradient, lineWidth: 7).blur(radius: 9)
            ringShape.strokeBorder(coreGradient, lineWidth: 1.5).opacity(0.85)
        }
        .frame(width: panelSize.width + 8, height: panelSize.height + 8)
        .frame(width: windowSize.width, height: windowSize.height)
    }

    @ViewBuilder
    private func wavefront(progress p: Double) -> some View {
        if reduceMotion {
            Rectangle()
        } else {
            let reach = CopyGlowGeometry.reach(panelSize: panelSize, origin: origin)
            let r = max(CopyGlowGeometry.bandRadius(progress: p, reach: reach), 1)
            let tail = CopyGlowGeometry.bandLength
            // Clear behind it, a trailing tail, a bright body, then a soft leading edge (about 70 pt, not a hard line).
            let stops = [
                Gradient.Stop(color: .clear, location: max(0, (r - tail) / r)),
                Gradient.Stop(color: .black.opacity(0.55), location: max(0, (r - tail * 0.48) / r)),
                Gradient.Stop(color: .black, location: max(0, (r - tail * 0.30) / r)),
                Gradient.Stop(color: .clear, location: 1),
            ]
            Rectangle().fill(RadialGradient(
                stops: stops,
                center: UnitPoint(x: origin.x / windowSize.width, y: origin.y / windowSize.height),
                startRadius: 0,
                endRadius: r
            ))
        }
    }
}
