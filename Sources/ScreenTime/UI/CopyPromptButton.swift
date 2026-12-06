import SwiftUI

private struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.14, y: rect.minY + rect.height * 0.54))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.40, y: rect.minY + rect.height * 0.80))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.86, y: rect.minY + rect.height * 0.22))
        return path
    }
}

private struct CopyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(DesignTokens.Motion.lensFade, value: configuration.isPressed)
    }
}

/// Round tinted-glass button that copies the prompt. Fills are drawn, not nested glass: real glass washes
/// out inside the panel's own glass (same reason the accent swatches are drawn).
struct CopyPromptButton: View {
    static let diameter: CGFloat = 26

    let isCopied: Bool
    let accent: Color
    let accentEnd: Color?
    let action: () -> Void

    @State private var isHovered = false
    /// True at rest: the ring pulse is parked fully faded. A copy rewinds it and plays it once.
    @State private var ringSpent = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let swap = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.20)
    private static let ring = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.56)

    private var tint: LinearGradient {
        DesignTokens.gradient(from: accent, to: accentEnd)
    }

    private var tintOpacity: Double {
        isCopied ? 0.54 : (isHovered ? 0.38 : 0.26)
    }

    private var iconColor: Color {
        isCopied ? .white : accent.mix(with: .white, by: 0.55, in: .perceptual)
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Color.white.opacity(0.08))
                Circle().fill(tint).opacity(tintOpacity)
                Circle().strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.42), accent.opacity(0.5)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.6
                )
                icons
            }
            .frame(width: Self.diameter, height: Self.diameter)
            .overlay { pulseRing }
            .contentShape(Circle())
        }
        .buttonStyle(CopyPressStyle())
        .onHover { hovering in
            withAnimation(DesignTokens.Motion.hover) { isHovered = hovering }
        }
        .onChange(of: isCopied) { _, copied in
            guard copied, !reduceMotion else { return }
            var rewind = Transaction()
            rewind.disablesAnimations = true
            withTransaction(rewind) { ringSpent = false }
            withAnimation(Self.ring) { ringSpent = true }
        }
        .animation(reduceMotion ? DesignTokens.Motion.reduced : Self.swap, value: isCopied)
        .help("Copy prompt")
        .accessibilityLabel(isCopied ? "Prompt copied" : "Copy prompt")
    }

    private var icons: some View {
        ZStack {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 11.5, weight: .semibold))
                .opacity(isCopied ? 0 : 1)
                .scaleEffect(isCopied && !reduceMotion ? 0.7 : 1)
                .blur(radius: isCopied && !reduceMotion ? 3 : 0)

            CheckShape()
                .trim(from: 0, to: isCopied ? 1 : 0)
                .stroke(style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
                .frame(width: 11, height: 11)
                .opacity(isCopied ? 1 : 0)
                .animation(reduceMotion ? DesignTokens.Motion.reduced : Self.swap.delay(isCopied ? 0.07 : 0), value: isCopied)
        }
        .foregroundStyle(iconColor)
    }

    private var pulseRing: some View {
        Circle()
            .strokeBorder(tint, lineWidth: 1.5)
            .opacity(ringSpent ? 0 : 0.6)
            .scaleEffect(ringSpent ? 1.45 : 1)
            .allowsHitTesting(false)
    }
}
