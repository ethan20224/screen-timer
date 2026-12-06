import SwiftUI

enum DesignTokens {
    enum Spacing {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
    }

    enum Radius {
        static let panel: CGFloat = 28
        static let cell: CGFloat = 3
        static let dayCell: CGFloat = 6
        static let monthHeader: CGFloat = 12
        static let card: CGFloat = 18
        static let lens: CGFloat = 12
    }

    enum History {
        static let cardPadding: CGFloat = 10
        static let scrollHeight: CGFloat = 280
        static let cellHeight: CGFloat = 38
        static let cellSpacing: CGFloat = 4
    }

    enum Motion {
        static let press = Animation.spring(response: 0.22, dampingFraction: 0.7)
        static let hover = Animation.easeOut(duration: 0.10)
        /// Critically damped: panel growth and selection changes settle without overshoot.
        static let expand = Animation.spring(response: 0.29, dampingFraction: 1.0)
        /// Closing is quicker than opening: the user has decided, the system should respond.
        static let collapse = Animation.spring(response: 0.22, dampingFraction: 1.0)
        static let lens = Animation.spring(response: 0.17, dampingFraction: 1.0)
        static let lensFade = Animation.easeOut(duration: 0.10)
        /// The hover bubble trails the cursor a hair behind it, so it feels carried rather than glued.
        static let lensTrail = Animation.spring(response: 0.16, dampingFraction: 1.0)
        /// How long the cursor must rest on a day before the first lens appears.
        static let lensDwell = Duration.milliseconds(450)
        static let reduced = Animation.easeOut(duration: 0.15)
        /// The fused controls fade in just after their drawer starts opening, and out before it closes,
        /// so they never show inside a half-sized box.
        static let drawerFadeIn = Animation.easeOut(duration: 0.17).delay(0.05)
        static let drawerFadeOut = Animation.easeOut(duration: 0.09)
        /// Accent colors tween beside layout changes instead of snapping.
        static let recolor = Animation.smooth(duration: 0.30)
    }

    enum PanelWidth {
        static let compact: CGFloat = 260
        static let expanded: CGFloat = 380
    }

    static let defaultAccentHex = "298C73"
    static let accent = Color(hex: defaultAccentHex)

    static let accentPresets = [
        defaultAccentHex, "3B82F6", "8B5CF6", "EC4899",
        "F97316", "EAB308", "EF4444", "06B6D4",
        "22C55E", "84CC16", "0EA5E9", "6366F1",
        "D946EF", "F43F5E", "FF7A59", "94A3B8",
    ]

    struct FusionPreset: Identifiable {
        let name: String
        let start: String
        let end: String
        var id: String { name }
    }

    static let fusionPresets = [
        FusionPreset(name: "Aurora", start: "22C55E", end: "8B5CF6"),
        FusionPreset(name: "Sunset", start: "F97316", end: "EC4899"),
        FusionPreset(name: "Ocean", start: "06B6D4", end: "6366F1"),
        FusionPreset(name: "Ember", start: "EAB308", end: "EF4444"),
        FusionPreset(name: "Candy", start: "EC4899", end: "0EA5E9"),
        FusionPreset(name: "Mint", start: "84CC16", end: defaultAccentHex),
    ]

    private static func intensity(forSeconds seconds: Int) -> Double {
        min(max(Double(seconds) / 3600.0 / 6.0, 0), 1)
    }

    /// The hue of a day: the solid accent, or a blend from `accent` (quiet days) to `accentEnd` (heavy days).
    /// Blended perceptually so e.g. blue -> orange does not pass through muddy grey.
    private static func baseColor(intensity: Double, accent: Color, accentEnd: Color?) -> Color {
        guard let accentEnd else { return accent }
        return accent.mix(with: accentEnd, by: intensity, in: .perceptual)
    }

    /// `fades: false` drops the pale-to-saturated opacity ramp for fused accents, so hours show only as
    /// hue. It has no effect on a solid accent: one flat color would carry no information.
    static func heatmapColor(
        forSeconds seconds: Int,
        accent: Color = accent,
        accentEnd: Color? = nil,
        fades: Bool = true
    ) -> Color {
        let intensity = intensity(forSeconds: seconds)
        guard intensity > 0 else {
            return Color.gray.opacity(0.12)
        }
        let base = baseColor(intensity: intensity, accent: accent, accentEnd: accentEnd)
        guard fades || accentEnd == nil else { return base }
        return base.opacity(0.18 + intensity * 0.82)
    }

    enum HeatmapTextTone: Equatable {
        case light
        case dark
        /// Translucent cell: the system label color reads fine on it.
        case adaptive
    }

    /// Heavy cells are near-opaque, so their label is chosen from the cell's own luminance. Pale accents
    /// (yellow, lime, slate) need dark text; white on them fails contrast.
    static func heatmapTextTone(
        forSeconds seconds: Int,
        accent: Color = accent,
        accentEnd: Color? = nil,
        fades: Bool = true
    ) -> HeatmapTextTone {
        let intensity = intensity(forSeconds: seconds)
        let isOpaque = !fades && accentEnd != nil
        guard intensity > 0, isOpaque || intensity > 0.75 else { return .adaptive }
        let base = baseColor(intensity: intensity, accent: accent, accentEnd: accentEnd)
        // White text holds at least 3:1 contrast against anything up to this luminance.
        return relativeLuminance(of: base) <= 0.30 ? .light : .dark
    }

    /// WCAG relative luminance from linear sRGB components.
    static func relativeLuminance(of color: Color) -> Double {
        let resolved = color.resolve(in: EnvironmentValues())
        return 0.2126 * Double(resolved.linearRed)
            + 0.7152 * Double(resolved.linearGreen)
            + 0.0722 * Double(resolved.linearBlue)
    }

    static func gradient(from start: Color, to end: Color?) -> LinearGradient {
        LinearGradient(colors: [start, end ?? start], startPoint: .leading, endPoint: .trailing)
    }
}
