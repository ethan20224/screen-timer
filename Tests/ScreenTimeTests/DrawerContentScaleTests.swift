import XCTest
@testable import ScreenTime

final class DrawerContentScaleTests: XCTestCase {
    func test_contentGrowsFromNinetySixPercentAsItFadesIn() {
        XCTAssertEqual(AccentSwatchRow.contentScale(forOpacity: 0, reduceMotion: false), 0.96, accuracy: 0.0001)
        XCTAssertEqual(AccentSwatchRow.contentScale(forOpacity: 0.5, reduceMotion: false), 0.98, accuracy: 0.0001)
        XCTAssertEqual(AccentSwatchRow.contentScale(forOpacity: 1, reduceMotion: false), 1, accuracy: 0.0001)
    }

    func test_reduceMotionKeepsTheContentAtFullSize() {
        for opacity in [0.0, 0.5, 1.0] {
            XCTAssertEqual(AccentSwatchRow.contentScale(forOpacity: opacity, reduceMotion: true), 1)
        }
    }
}
