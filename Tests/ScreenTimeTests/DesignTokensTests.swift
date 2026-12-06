import SwiftUI
import XCTest
@testable import ScreenTime

final class DesignTokensTests: XCTestCase {
    private func rgb(_ color: Color) -> (r: Float, g: Float, b: Float, a: Float) {
        let resolved = color.resolve(in: EnvironmentValues())
        return (resolved.red, resolved.green, resolved.blue, resolved.opacity)
    }

    private let red = Color(hex: "FF0000")
    private let blue = Color(hex: "0000FF")
    private let sixHours = 6 * 3600

    func test_heatmapColorIncreasesWithMoreTime() {
        let low = DesignTokens.heatmapColor(forSeconds: 0)
        let high = DesignTokens.heatmapColor(forSeconds: sixHours)
        XCTAssertNotEqual(low, high)
    }

    func test_swatchPresetsIncludeDefaultAccentAndAreUnique() {
        let hexes = DesignTokens.accentPresets.map { $0.uppercased() }
        XCTAssertTrue(hexes.contains(DesignTokens.defaultAccentHex.uppercased()))
        XCTAssertEqual(Set(hexes).count, hexes.count)
    }

    func test_paletteHasSixteenValidHexColors() {
        XCTAssertEqual(DesignTokens.accentPresets.count, 16)
        for hex in DesignTokens.accentPresets {
            XCTAssertEqual(hex.count, 6, hex)
            XCTAssertNotNil(UInt32(hex, radix: 16), hex)
        }
    }

    func test_fusionPresetsUseOnlyPaletteColorsAndDifferentEnds() {
        let palette = Set(DesignTokens.accentPresets.map { $0.uppercased() })
        for preset in DesignTokens.fusionPresets {
            XCTAssertTrue(palette.contains(preset.start.uppercased()), preset.name)
            XCTAssertTrue(palette.contains(preset.end.uppercased()), preset.name)
            XCTAssertNotEqual(preset.start, preset.end, preset.name)
        }
        XCTAssertEqual(Set(DesignTokens.fusionPresets.map(\.name)).count, DesignTokens.fusionPresets.count)
    }

    func test_zeroTimeIsNeutralGreyEvenWhenFused() {
        let solid = DesignTokens.heatmapColor(forSeconds: 0, accent: red)
        let fused = DesignTokens.heatmapColor(forSeconds: 0, accent: red, accentEnd: blue)
        XCTAssertEqual(solid, fused)
    }

    func test_fusedRampRunsFromStartColorToEndColor() {
        let quiet = rgb(DesignTokens.heatmapColor(forSeconds: 60, accent: red, accentEnd: blue))
        let heavy = rgb(DesignTokens.heatmapColor(forSeconds: sixHours, accent: red, accentEnd: blue))
        XCTAssertGreaterThan(quiet.r, 0.9)
        XCTAssertLessThan(quiet.b, 0.1)
        XCTAssertLessThan(heavy.r, 0.05)
        XCTAssertGreaterThan(heavy.b, 0.95)
        XCTAssertEqual(heavy.a, 1, accuracy: 0.001)
    }

    func test_solidRampIsUnchangedByNilEnd() {
        let a = DesignTokens.heatmapColor(forSeconds: 3 * 3600, accent: red)
        let b = DesignTokens.heatmapColor(forSeconds: 3 * 3600, accent: red, accentEnd: nil)
        XCTAssertEqual(a, b)
    }

    func test_midpointDiffersFromBothEnds() {
        let mid = rgb(DesignTokens.heatmapColor(forSeconds: 3 * 3600, accent: red, accentEnd: blue))
        XCTAssertGreaterThan(mid.r, 0.05)
        XCTAssertGreaterThan(mid.b, 0.05)
    }

    func test_luminanceOrdersBlackBelowYellowBelowWhite() {
        let black = DesignTokens.relativeLuminance(of: Color(hex: "000000"))
        let yellow = DesignTokens.relativeLuminance(of: Color(hex: "EAB308"))
        let white = DesignTokens.relativeLuminance(of: Color(hex: "FFFFFF"))
        XCTAssertEqual(black, 0, accuracy: 0.001)
        XCTAssertEqual(white, 1, accuracy: 0.001)
        XCTAssertGreaterThan(yellow, 0.3)
    }

    func test_lightDaysKeepAdaptiveText() {
        XCTAssertEqual(DesignTokens.heatmapTextTone(forSeconds: 3600), .adaptive)
        XCTAssertEqual(DesignTokens.heatmapTextTone(forSeconds: 0), .adaptive)
    }

    func test_heavyDaysOnDarkAccentUseLightText() {
        let tone = DesignTokens.heatmapTextTone(forSeconds: sixHours, accent: Color(hex: "8B5CF6"))
        XCTAssertEqual(tone, .light)
    }

    func test_heavyDaysOnPaleAccentsUseDarkText() {
        for hex in ["EAB308", "84CC16", "94A3B8", "22C55E"] {
            let tone = DesignTokens.heatmapTextTone(forSeconds: sixHours, accent: Color(hex: hex))
            XCTAssertEqual(tone, .dark, hex)
        }
    }

    func test_heavyDaysFollowTheBlendedEndColorWhenFused() {
        let tone = DesignTokens.heatmapTextTone(forSeconds: sixHours, accent: Color(hex: "8B5CF6"), accentEnd: Color(hex: "EAB308"))
        XCTAssertEqual(tone, .dark)
    }

    // MARK: - Fused without intensity fade

    func test_fusedWithoutFadeIsFullyOpaqueForEveryActiveDay() {
        for seconds in [60, 3600, 3 * 3600, sixHours] {
            let color = rgb(DesignTokens.heatmapColor(forSeconds: seconds, accent: red, accentEnd: blue, fades: false))
            XCTAssertEqual(color.a, 1, accuracy: 0.001, "\(seconds)s")
        }
    }

    func test_fusedWithoutFadeStillBlendsByHours() {
        let quiet = rgb(DesignTokens.heatmapColor(forSeconds: 60, accent: red, accentEnd: blue, fades: false))
        let heavy = rgb(DesignTokens.heatmapColor(forSeconds: sixHours, accent: red, accentEnd: blue, fades: false))
        XCTAssertGreaterThan(quiet.r, 0.9)
        XCTAssertGreaterThan(heavy.b, 0.95)
    }

    func test_fusedWithoutFadeKeepsEmptyDaysGrey() {
        let fused = DesignTokens.heatmapColor(forSeconds: 0, accent: red, accentEnd: blue, fades: false)
        XCTAssertEqual(fused, DesignTokens.heatmapColor(forSeconds: 0, accent: red))
    }

    func test_solidAlwaysFadesEvenIfFadeFlagIsOff() {
        let flagged = DesignTokens.heatmapColor(forSeconds: 3600, accent: red, fades: false)
        XCTAssertEqual(flagged, DesignTokens.heatmapColor(forSeconds: 3600, accent: red))
        XCTAssertLessThan(rgb(flagged).a, 0.5)
    }

    func test_flatFusedCellsPickTextFromLuminanceEvenOnQuietDays() {
        // Opaque yellow at 1h needs dark text; the translucent default would have said adaptive.
        XCTAssertEqual(DesignTokens.heatmapTextTone(forSeconds: 3600, accent: Color(hex: "EAB308"), accentEnd: Color(hex: "EF4444"), fades: false), .dark)
        XCTAssertEqual(DesignTokens.heatmapTextTone(forSeconds: 3600, accent: Color(hex: "8B5CF6"), accentEnd: Color(hex: "6366F1"), fades: false), .light)
        XCTAssertEqual(DesignTokens.heatmapTextTone(forSeconds: 0, accent: red, accentEnd: blue, fades: false), .adaptive)
    }

    func test_fadingDefaultIsUnchanged() {
        XCTAssertEqual(DesignTokens.heatmapTextTone(forSeconds: 3600, accent: Color(hex: "EAB308"), accentEnd: Color(hex: "EF4444")), .adaptive)
    }
}
