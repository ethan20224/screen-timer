import SwiftUI

/// The Antigravity logo as a small frosted tile lit from behind: warm light above, blue below, the mark's
/// own colours bleeding through the glass. Drawn fills rather than nested `.glassEffect`, which washes out
/// inside the card's own glass.
struct AntigravityMark: View {
    private static let slot: CGFloat = 20
    private static let markSize: CGFloat = 13
    static let glow = 0.22

    private var tile: RoundedRectangle {
        RoundedRectangle(cornerRadius: Self.slot * 0.28, style: .continuous)
    }

    var body: some View {
        // The tile and mark define the 20 pt slot; the glow sits in `background`, which never affects layout,
        // so its oversized blurred copy cannot stretch the tile.
        ZStack {
            tile.fill(LinearGradient(
                colors: [.white.opacity(0.14), .white.opacity(0.04)],
                startPoint: .top,
                endPoint: .bottom
            ))
            tile.strokeBorder(.white.opacity(0.4), lineWidth: 0.6)
            tile.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.55), .clear], startPoint: .top, endPoint: .center),
                lineWidth: 0.8
            )
            logo.frame(width: Self.markSize, height: Self.markSize)
        }
        .frame(width: Self.slot, height: Self.slot)
        .background { lightBehind }
        .accessibilityHidden(true)
    }

    /// Warm light above, blue below, and a blurred copy of the mark, all seen through the frosted tile.
    private var lightBehind: some View {
        ZStack {
            tile.fill(Color(hex: "FC8A3D").opacity(0.55 * Self.glow)).blur(radius: 3.5).offset(y: -2)
            tile.fill(Color(hex: "3186FF").opacity(0.70 * Self.glow)).blur(radius: 4.5).offset(y: 3)
            logo
                .frame(width: Self.slot * 1.7, height: Self.slot * 1.7)
                .blur(radius: 4)
                .saturation(1.7)
                .opacity(0.85 * Self.glow)
        }
        .frame(width: Self.slot, height: Self.slot)
    }

    @ViewBuilder
    private var logo: some View {
        if let image = AntigravityLogo.image {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
        }
    }
}
