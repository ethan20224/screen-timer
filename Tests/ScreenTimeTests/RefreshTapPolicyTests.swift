import XCTest
@testable import ScreenTime

final class RefreshTapPolicyTests: XCTestCase {
    func test_aTapStartsARefreshOnlyWhenNoneIsRunning() {
        XCTAssertTrue(RefreshTapPolicy.startsRefresh(isRefreshing: false))
        XCTAssertFalse(RefreshTapPolicy.startsRefresh(isRefreshing: true))
    }

    func test_aTurnIsNeverStackedOnOneInFlight() {
        XCTAssertFalse(RefreshTapPolicy.startsTurn(isTurning: true, reduceMotion: false))
    }

    func test_onceTheTurnEndsTheButtonTurnsAgain() {
        XCTAssertTrue(RefreshTapPolicy.startsTurn(isTurning: false, reduceMotion: false))
    }

    func test_reduceMotionNeverTurns() {
        XCTAssertFalse(RefreshTapPolicy.startsTurn(isTurning: false, reduceMotion: true))
    }
}
