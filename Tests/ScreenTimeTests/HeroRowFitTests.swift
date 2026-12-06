import AppKit
import SwiftUI
import XCTest
@testable import ScreenTime

@MainActor
final class HeroRowFitTests: XCTestCase {
    /// Compact panel: 260 pt wide, 16 pt padding each side.
    private let compactInnerWidth: CGFloat = 260 - 16 * 2

    private func idealWidth(seconds: Int, copied: Bool = false) -> CGFloat {
        NSHostingView(rootView: HeroRow(
            seconds: seconds,
            typographyStyle: .roundedMedium,
            accent: DesignTokens.accent,
            accentEnd: nil,
            isCopied: copied,
            onCopy: {}
        )).fittingSize.width
    }

    func test_longestTimeFitsBesideTheButtonInTheCompactPanel() {
        let width = idealWidth(seconds: 23 * 3600 + 59 * 60 + 59)
        XCTAssertLessThanOrEqual(width, compactInnerWidth, "23h 59m :59 plus the button needs \(width) pt")
    }

    func test_shortTimeFits() {
        XCTAssertLessThanOrEqual(idealWidth(seconds: 0), compactInnerWidth)
    }

    func test_copiedStateDoesNotChangeTheRowWidth() {
        let seconds = 11 * 3600 + 21 * 60
        XCTAssertEqual(idealWidth(seconds: seconds, copied: true), idealWidth(seconds: seconds, copied: false), accuracy: 0.5)
    }
}
