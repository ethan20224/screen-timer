import AppKit
import SwiftUI

/// Borderless, see-through, click-through, and never key or main: it must not steal focus, because a
/// MenuBarExtra panel closes the moment it stops being key.
final class GlowPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        collectionBehavior = [.transient, .ignoresCycle]
    }
}

/// Plays the copy glow in a child window of the panel, so it moves and closes with the panel.
@MainActor
final class CopyGlowController {
    private let schedule: (Duration, @escaping @MainActor () -> Void) -> Void
    private weak var parent: NSWindow?
    private var glow: GlowPanel?
    private var generation = 0

    init(
        schedule: @escaping (Duration, @escaping @MainActor () -> Void) -> Void = { delay, work in
            Task { @MainActor in
                try? await Task.sleep(for: delay)
                work()
            }
        }
    ) {
        self.schedule = schedule
    }

    func attach(to window: NSWindow?) {
        parent = window
    }

    /// `buttonCenter` is in the panel's own coordinates, top-left origin.
    func play(buttonCenter: CGPoint, accent: Color, accentEnd: Color?, reduceMotion: Bool) {
        guard let parent else { return }
        cancel()

        let frame = CopyGlowGeometry.windowFrame(forPanel: parent.frame)
        let panel = GlowPanel(frame: frame)
        panel.level = parent.level
        panel.contentView = NSHostingView(rootView: CopyGlowView(
            startDate: .now,
            panelSize: parent.frame.size,
            origin: CopyGlowGeometry.rippleOrigin(buttonCenter: buttonCenter),
            accent: accent,
            accentEnd: accentEnd,
            reduceMotion: reduceMotion
        ))
        parent.addChildWindow(panel, ordered: .above)
        glow = panel

        generation += 1
        let mine = generation
        schedule(.seconds(CopyGlowGeometry.duration + 0.1)) { [weak self] in
            guard let self, self.generation == mine else { return }
            self.cancel()
        }
    }

    /// Also called when the panel hides mid-glow, so no stray window outlives it.
    func cancel() {
        guard let glow else { return }
        glow.parent?.removeChildWindow(glow)
        glow.orderOut(nil)
        glow.contentView = nil
        self.glow = nil
    }
}
