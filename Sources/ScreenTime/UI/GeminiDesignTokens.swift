import SwiftUI

/// Locked visual tokens for the Gemini Luminous Smoked Lens card,
/// grounded in Google's AI-Era hue-shifting color language and macOS Liquid Glass.
enum GeminiDesignTokens {
    struct EnergyPalette: Sendable {
        /// Diffused translucent tail at the origin of the energy bar.
        let tail: Color
        /// Saturated mid-body hue.
        let body: Color
        /// Hue-shifted luminous leading edge (blue -> cyan, gold -> peach-rose, coral -> hot pink).
        let leadingEdge: Color
        /// Incandescent crest right at the bar tip.
        let tipHighlight: Color
        /// Subtle rim catch-light & dotted caustic hue along the bottom lip.
        let rimHalo: Color
        /// Secondary tinted caption color for warm/critical emphasis.
        let badgeTint: Color
    }

    static func palette(for tone: GeminiEnergyTone, scheme: ColorScheme) -> EnergyPalette {
        switch (tone, scheme) {
        case (.calm, .dark):
            return EnergyPalette(
                tail: Color(hex: "2563EB"),
                body: Color(hex: "4285F4"),
                leadingEdge: Color(hex: "4EE6FF"),
                tipHighlight: Color(hex: "D9FAFF"),
                rimHalo: Color(hex: "46DCFF"),
                badgeTint: Color(hex: "7DD3FC")
            )
        case (.calm, _):
            return EnergyPalette(
                tail: Color(hex: "1D4ED8"),
                body: Color(hex: "2563EB"),
                leadingEdge: Color(hex: "06B6D4"),
                tipHighlight: Color(hex: "22D3EE"),
                rimHalo: Color(hex: "0284C7"),
                badgeTint: Color(hex: "0369A1")
            )
        case (.warm, .dark):
            return EnergyPalette(
                tail: Color(hex: "D97706"),
                body: Color(hex: "FABB05"),
                leadingEdge: Color(hex: "FF94A8"),
                tipHighlight: Color(hex: "FFF1E0"),
                rimHalo: Color(hex: "FFB347"),
                badgeTint: Color(hex: "FCD34D")
            )
        case (.warm, _):
            return EnergyPalette(
                tail: Color(hex: "B45309"),
                body: Color(hex: "D97706"),
                leadingEdge: Color(hex: "E11D48"),
                tipHighlight: Color(hex: "FB7185"),
                rimHalo: Color(hex: "D97706"),
                badgeTint: Color(hex: "B45309")
            )
        case (.critical, .dark):
            return EnergyPalette(
                tail: Color(hex: "DC2626"),
                body: Color(hex: "EA4335"),
                leadingEdge: Color(hex: "FF6DA8"),
                tipHighlight: Color(hex: "FFE4EF"),
                rimHalo: Color(hex: "FF5E92"),
                badgeTint: Color(hex: "FDA4AF")
            )
        case (.critical, _):
            return EnergyPalette(
                tail: Color(hex: "B91C1C"),
                body: Color(hex: "DC2626"),
                leadingEdge: Color(hex: "EC4899"),
                tipHighlight: Color(hex: "F472B6"),
                rimHalo: Color(hex: "DC2626"),
                badgeTint: Color(hex: "BE123C")
            )
        }
    }

    /// Four-color Google AI-Era prismatic spectrum with luminous "1 + 1 = 3" bridge hues.
    static let prismaticStops: [Gradient.Stop] = [
        .init(color: .clear, location: 0.00),
        .init(color: Color(hex: "4285F4").opacity(0.0), location: 0.14),
        .init(color: Color(hex: "4285F4"), location: 0.30),
        .init(color: Color(hex: "38D6FF"), location: 0.44),
        .init(color: Color(hex: "34A853"), location: 0.54),
        .init(color: Color(hex: "FABB05"), location: 0.66),
        .init(color: Color(hex: "EA4335"), location: 0.78),
        .init(color: Color(hex: "C06CFF"), location: 0.90),
        .init(color: .clear, location: 1.00),
    ]

    /// Four-color sparkle gradient anchored in Google's brightened AI-Era hues.
    static let sparkleColors: [Color] = [
        Color(hex: "4285F4"),
        Color(hex: "38D6FF"),
        Color(hex: "34A853"),
        Color(hex: "FABB05"),
        Color(hex: "EA4335"),
        Color(hex: "B96BFF"),
        Color(hex: "4285F4"),
    ]

    enum Surface {
        /// Translucent smoked veil bridging warm frosted Settings above into deep twilight lens below.
        static func veilGradient(scheme: ColorScheme) -> LinearGradient {
            if scheme == .dark {
                return LinearGradient(
                    colors: [
                        Color(hex: "070D12").opacity(0.14),
                        Color(hex: "050B10").opacity(0.42),
                        Color(hex: "040A0E").opacity(0.62),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                return LinearGradient(
                    colors: [
                        Color.white.opacity(0.18),
                        Color(hex: "EBF4FF").opacity(0.26),
                        Color(hex: "DCEEFF").opacity(0.36),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }

        static func trackFill(scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)
        }

        static func trackStroke(scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.07)
        }

        static func topSpecularStroke(scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.18) : Color.white.opacity(0.70)
        }

        static func primaryInk(scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.95) : Color.black.opacity(0.88)
        }

        static func secondaryInk(scheme: ColorScheme) -> Color {
            scheme == .dark ? Color(hex: "C8DBE8").opacity(0.72) : Color(hex: "1E293B").opacity(0.66)
        }

        static func tertiaryInk(scheme: ColorScheme) -> Color {
            scheme == .dark ? Color(hex: "A9C2D4").opacity(0.52) : Color(hex: "334155").opacity(0.48)
        }
    }

    enum Motion {
        /// Strong ease-out curve for bar fills and micro state shifts (fast response, calm settle).
        static let barFill = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.31)
        static let modeFlip = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.20)
        static let rimFade = Animation.easeOut(duration: 0.36)
        static let press = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.10)
        static let hoverDwell = Duration.milliseconds(240)
        /// The refresh button turns once for this long, whatever the fetch takes.
        static let refreshSpinSeconds = 0.8
        static let refreshSpin = Animation.timingCurve(0.65, 0, 0.35, 1, duration: refreshSpinSeconds)
    }
}
