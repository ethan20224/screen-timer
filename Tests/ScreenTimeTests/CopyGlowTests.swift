import AppKit
import SwiftUI
import XCTest
@testable import ScreenTime

@MainActor
final class CopyGlowTests: XCTestCase {
    // MARK: geometry and timing

    func test_windowFrameOutsetsThePanelFortyPointsEachSide() {
        for width in [CGFloat(260), 380] {
            let panel = CGRect(x: 100, y: 200, width: width, height: 300)
            let frame = CopyGlowGeometry.windowFrame(forPanel: panel)
            XCTAssertEqual(frame.minX, 60); XCTAssertEqual(frame.minY, 160)
            XCTAssertEqual(frame.width, width + 80); XCTAssertEqual(frame.height, 380)
        }
    }

    func test_rippleOriginIsTheButtonCentreShiftedByTheMargin() {
        XCTAssertEqual(CopyGlowGeometry.rippleOrigin(buttonCenter: CGPoint(x: 229, y: 36)), CGPoint(x: 269, y: 76))
    }

    func test_progressClampsToZeroOne() {
        XCTAssertEqual(CopyGlowGeometry.progress(elapsed: -1), 0)
        XCTAssertEqual(CopyGlowGeometry.progress(elapsed: 0), 0)
        XCTAssertEqual(CopyGlowGeometry.progress(elapsed: 0.8), 0.5, accuracy: 0.0001)
        XCTAssertEqual(CopyGlowGeometry.progress(elapsed: 1.6), 1)
        XCTAssertEqual(CopyGlowGeometry.progress(elapsed: 5), 1)
    }

    func test_bandRadiusGrowsFromZeroToReachAndNeverShrinks() {
        XCTAssertEqual(CopyGlowGeometry.bandRadius(progress: 0, reach: 500), 0)
        XCTAssertEqual(CopyGlowGeometry.bandRadius(progress: 1, reach: 500), 500)
        var last: CGFloat = -1
        for step in 0...20 {
            let radius = CopyGlowGeometry.bandRadius(progress: Double(step) / 20, reach: 500)
            XCTAssertGreaterThanOrEqual(radius, last)
            last = radius
        }
        XCTAssertLessThan(CopyGlowGeometry.bandRadius(progress: 0.1, reach: 500), 30, "gentle start, no burst out of the button")
        XCTAssertEqual(CopyGlowGeometry.bandRadius(progress: 0.5, reach: 500), 250, accuracy: 0.5, "ease-in-out is symmetric")
    }

    func test_reachIsFarthestPanelCornerPlusTailAtAnyPanelSize() {
        let origin = CopyGlowGeometry.rippleOrigin(buttonCenter: CGPoint(x: 229, y: 36))
        let compact = CopyGlowGeometry.reach(panelSize: CGSize(width: 260, height: 300), origin: origin)
        XCTAssertEqual(compact, hypot(229, 264) + CopyGlowGeometry.bandLength, accuracy: 0.5)
        let expanded = CopyGlowGeometry.reach(
            panelSize: CGSize(width: 380, height: 700),
            origin: CopyGlowGeometry.rippleOrigin(buttonCenter: CGPoint(x: 349, y: 36))
        )
        XCTAssertEqual(expanded, hypot(349, 664) + CopyGlowGeometry.bandLength, accuracy: 0.5)
        XCTAssertGreaterThan(expanded, compact)
    }

    func test_rippleOpacityEnvelope() {
        XCTAssertEqual(CopyGlowGeometry.rippleOpacity(progress: 0), 0)
        XCTAssertEqual(CopyGlowGeometry.rippleOpacity(progress: 1), 0)
        for p in [0.3, 0.4, 0.5] { XCTAssertEqual(CopyGlowGeometry.rippleOpacity(progress: p), 1, accuracy: 0.0001, "p \(p)") }
        XCTAssertLessThan(CopyGlowGeometry.rippleOpacity(progress: 0.8), 1)
        XCTAssertGreaterThan(CopyGlowGeometry.rippleOpacity(progress: 0.8), 0)
    }

    func test_peakBrightnessIsEightyEightPointFivePercentOfFullStrength() {
        XCTAssertEqual(CopyGlowGeometry.peakBrightness, 0.875, accuracy: 1e-9)
    }

    func test_glowDoesNotSnapOnItTakesRoughlyHalfASecondToBeFullyThere() {
        // 0.2 s in (progress 0.125) it must still be under half strength.
        XCTAssertLessThan(CopyGlowGeometry.rippleOpacity(progress: 0.2 / CopyGlowGeometry.duration), 0.5)
    }

    func test_noFrameToFrameJumpInBrightnessOrFrontSpeedAtSixtyFramesPerSecond() {
        let step = (1.0 / 60) / CopyGlowGeometry.duration
        let reach: CGFloat = 600
        var previousOpacity = 0.0, previousFadeOpacity = 0.0, previousRadius: CGFloat = 0
        var p = step
        while p <= 1 {
            let opacity = CopyGlowGeometry.rippleOpacity(progress: p)
            let fade = CopyGlowGeometry.fadeOpacity(progress: p)
            let radius = CopyGlowGeometry.bandRadius(progress: p, reach: reach)
            XCTAssertLessThan(abs(opacity - previousOpacity), 0.06, "ripple brightness jumped at p \(p)")
            XCTAssertLessThan(abs(fade - previousFadeOpacity), 0.06, "fade brightness jumped at p \(p)")
            XCTAssertLessThan(radius - previousRadius, reach * 0.02, "front lurched at p \(p)")
            previousOpacity = opacity; previousFadeOpacity = fade; previousRadius = radius
            p += step
        }
    }

    func test_brightnessRisesOnceThenFallsOnce() {
        var peaked = false, last = 0.0
        for step in 0...200 {
            let value = CopyGlowGeometry.rippleOpacity(progress: Double(step) / 200)
            if value < last - 1e-9 { peaked = true }
            if peaked { XCTAssertLessThanOrEqual(value, last + 1e-9, "brightness came back up (a blink) at step \(step)") }
            last = value
        }
    }

    func test_reduceMotionFadeRisesThenFallsAndEndsAtZero() {
        XCTAssertEqual(CopyGlowGeometry.fadeOpacity(progress: 0), 0)
        XCTAssertEqual(CopyGlowGeometry.fadeOpacity(progress: 1), 0)
        XCTAssertGreaterThan(CopyGlowGeometry.fadeOpacity(progress: 0.35), 0.5)
        XCTAssertLessThanOrEqual(CopyGlowGeometry.fadeOpacity(progress: 0.35), 1)
    }

    // MARK: child window

    @MainActor
    private final class ScheduleBox {
        var items: [(delay: Duration, work: @MainActor () -> Void)] = []
    }

    private func makeParent(width: CGFloat = 260) -> NSWindow {
        NSWindow(contentRect: NSRect(x: 100, y: 200, width: width, height: 300), styleMask: [.borderless], backing: .buffered, defer: true)
    }

    private func makeController() -> (CopyGlowController, ScheduleBox) {
        let box = ScheduleBox()
        return (CopyGlowController(schedule: { delay, work in box.items.append((delay, work)) }), box)
    }

    private func play(_ controller: CopyGlowController, reduceMotion: Bool = false) {
        controller.play(buttonCenter: CGPoint(x: 229, y: 36), accent: .orange, accentEnd: nil, reduceMotion: reduceMotion)
    }

    func test_playAddsOneClickThroughNonKeyChildWindowAroundThePanel() throws {
        let parent = makeParent()
        let (controller, _) = makeController()
        controller.attach(to: parent)
        play(controller)
        XCTAssertEqual(parent.childWindows?.count, 1)
        let glow = try XCTUnwrap(parent.childWindows?.first as? NSPanel)
        XCTAssertTrue(glow.ignoresMouseEvents)
        XCTAssertFalse(glow.canBecomeKey)
        XCTAssertFalse(glow.canBecomeMain)
        XCTAssertFalse(glow.isOpaque)
        XCTAssertFalse(glow.hasShadow)
        XCTAssertEqual(glow.frame, CopyGlowGeometry.windowFrame(forPanel: parent.frame))
    }

    func test_glowFrameFollowsTheLiveWindowFrameCompactAndExpanded() throws {
        for width in [CGFloat(260), 380] {
            let parent = makeParent(width: width)
            let (controller, _) = makeController()
            controller.attach(to: parent)
            play(controller)
            XCTAssertEqual(parent.childWindows?.first?.frame.width, width + 80)
        }
    }

    func test_theScheduledHideRemovesTheWindow() {
        let parent = makeParent()
        let (controller, box) = makeController()
        controller.attach(to: parent)
        play(controller)
        XCTAssertEqual(box.items.count, 1)
        XCTAssertGreaterThanOrEqual(box.items[0].delay, .milliseconds(1200))
        box.items[0].work()
        XCTAssertEqual(parent.childWindows?.count ?? 0, 0)
    }

    func test_cancelRemovesTheWindowAtOnce() {
        let parent = makeParent()
        let (controller, _) = makeController()
        controller.attach(to: parent)
        play(controller)
        controller.cancel()
        XCTAssertEqual(parent.childWindows?.count ?? 0, 0)
    }

    func test_playingAgainLeavesExactlyOneWindowAndTheOldTimerIsStale() {
        let parent = makeParent()
        let (controller, box) = makeController()
        controller.attach(to: parent)
        play(controller)
        play(controller)
        XCTAssertEqual(parent.childWindows?.count, 1)
        box.items[0].work()
        XCTAssertEqual(parent.childWindows?.count, 1, "the first timer must not remove the second glow")
        box.items[1].work()
        XCTAssertEqual(parent.childWindows?.count ?? 0, 0)
    }

    func test_reduceMotionStillShowsTheGlow() {
        let parent = makeParent()
        let (controller, _) = makeController()
        controller.attach(to: parent)
        play(controller, reduceMotion: true)
        XCTAssertEqual(parent.childWindows?.count, 1)
    }

    func test_playWithoutAPanelWindowDoesNothing() {
        let (controller, box) = makeController()
        play(controller)
        XCTAssertTrue(box.items.isEmpty)
    }
}
