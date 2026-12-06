import AppKit
import XCTest
@testable import ScreenTime

@MainActor
final class PanelWindowStyleTests: XCTestCase {
    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 260, height: 300), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
        window.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 300))
        return window
    }

    func test_windowIsTransparentSoClippedCornersShowTheDesktop() {
        let window = makeWindow()
        PanelWindowStyle.apply(to: window)
        XCTAssertFalse(window.isOpaque)
        XCTAssertEqual(window.backgroundColor, .clear)
    }

    func test_wholeWindowFrameIsClippedToThePanelsTwentyEightPointContinuousCorner() throws {
        let window = makeWindow()
        PanelWindowStyle.apply(to: window)
        let frameLayer = try XCTUnwrap(window.contentView?.superview?.layer)
        XCTAssertEqual(frameLayer.cornerRadius, DesignTokens.Radius.panel)
        XCTAssertEqual(frameLayer.cornerCurve, .continuous)
        XCTAssertTrue(frameLayer.masksToBounds)
        let contentLayer = try XCTUnwrap(window.contentView?.layer)
        XCTAssertEqual(contentLayer.cornerRadius, DesignTokens.Radius.panel)
        XCTAssertTrue(contentLayer.masksToBounds)
    }

    func test_applyingToNoWindowDoesNothing() {
        PanelWindowStyle.apply(to: nil)
    }
}
