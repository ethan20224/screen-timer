import AppKit
import SwiftUI
import XCTest
@testable import ScreenTime

@MainActor
final class DrawerLayoutTests: XCTestCase {
    private func size(progress: CGFloat) -> CGSize {
        NSHostingView(rootView: DrawerLayout(progress: progress) {
            Color.blue.frame(width: 100, height: 60)
        }).fittingSize
    }

    func test_heightFollowsProgress() {
        XCTAssertEqual(size(progress: 0).height, 0, accuracy: 0.5)
        XCTAssertEqual(size(progress: 0.5).height, 30, accuracy: 0.5)
        XCTAssertEqual(size(progress: 1).height, 60, accuracy: 0.5)
    }

    func test_widthIsTheChildsWidthAtEveryProgress() {
        for progress in [CGFloat(0), 0.5, 1] {
            XCTAssertEqual(size(progress: progress).width, 100, accuracy: 0.5, "progress \(progress)")
        }
    }

    func test_overshootBelowZeroNeverGivesNegativeHeight() {
        XCTAssertEqual(size(progress: -0.2).height, 0, accuracy: 0.5)
    }

    func test_fusedRowIsTallerThanSolidByTheDrawer() {
        func rowHeight(endHex: String) -> CGFloat {
            NSHostingView(rootView: AccentSwatchRow(
                startHex: .constant("F97316"),
                endHex: .constant(endHex),
                fadesWithIntensity: .constant(false)
            ).frame(width: 290)).fittingSize.height
        }
        XCTAssertGreaterThan(rowHeight(endHex: "D946EF"), rowHeight(endHex: "") + 40)
    }
}
