import AppKit
import XCTest
@testable import ScreenTime

@MainActor
final class MenuBarGlyphTests: XCTestCase {
    /// Largest channel spread among visible pixels; a monochrome (template-like) image scores ~0.
    private func maxColorSpread(_ image: NSImage) -> CGFloat {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return 0 }
        var spread: CGFloat = 0
        for x in 0..<rep.pixelsWide {
            for y in 0..<rep.pixelsHigh {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), c.alphaComponent > 0.5 else { continue }
                spread = max(spread, max(c.redComponent, c.greenComponent, c.blueComponent)
                    - min(c.redComponent, c.greenComponent, c.blueComponent))
            }
        }
        return spread
    }

    func test_glyphIsNonTemplateSoMenuBarKeepsItsColor() {
        let image = MenuBarGlyph.image(startHex: "F97316", endHex: "EC4899")
        XCTAssertFalse(image.isTemplate)
        XCTAssertGreaterThan(image.size.width, 0)
        XCTAssertGreaterThan(image.size.height, 0)
    }

    func test_glyphActuallyContainsColor() {
        XCTAssertGreaterThan(maxColorSpread(MenuBarGlyph.image(startHex: "F97316", endHex: "EC4899")), 0.4)
        XCTAssertGreaterThan(maxColorSpread(MenuBarGlyph.image(startHex: "3B82F6", endHex: "")), 0.4)
    }

    func test_fusedGlyphDiffersFromSolidGlyph() {
        let solid = MenuBarGlyph.image(startHex: "F97316", endHex: "")
        let fused = MenuBarGlyph.image(startHex: "F97316", endHex: "3B82F6")
        XCTAssertNotEqual(solid.tiffRepresentation, fused.tiffRepresentation)
    }
}
