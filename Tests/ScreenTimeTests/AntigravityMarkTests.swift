import AppKit
import SwiftUI
import XCTest
@testable import ScreenTime

@MainActor
final class AntigravityMarkTests: XCTestCase {
    func test_embeddedLogoDecodesAs128PixelImage() throws {
        let image = try XCTUnwrap(AntigravityLogo.image)
        let rep = try XCTUnwrap(image.representations.first)
        XCTAssertEqual(rep.pixelsWide, 128)
        XCTAssertEqual(rep.pixelsHigh, 128)
    }

    func test_markOccupiesAnExactTwentyPointSlot() {
        let size = NSHostingView(rootView: AntigravityMark()).fittingSize
        XCTAssertEqual(size.width, 20, accuracy: 0.5)
        XCTAssertEqual(size.height, 20, accuracy: 0.5)
    }

    func test_logoGlowIsDialledDownATadMore() {
        XCTAssertEqual(AntigravityMark.glow, 0.22, accuracy: 1e-9)
    }
}
