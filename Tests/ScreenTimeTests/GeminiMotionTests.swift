import XCTest
@testable import ScreenTime

final class GeminiMotionTests: XCTestCase {
    func test_refreshButtonTurnsOnceForEightTenthsOfASecond() {
        XCTAssertEqual(GeminiDesignTokens.Motion.refreshSpinSeconds, 0.8, accuracy: 0.0001)
    }
}
