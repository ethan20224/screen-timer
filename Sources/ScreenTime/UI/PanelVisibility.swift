import AppKit
import SwiftUI

/// Whether the menu bar panel is actually on screen. MenuBarExtra keeps its content alive while the
/// panel is hidden and does not reliably pair onAppear/onDisappear with showing it, so the window is the
/// only trustworthy signal for starting and stopping live work (clocks, polling, perpetual animation).
@MainActor
final class PanelVisibility: ObservableObject {
    @Published private(set) var isVisible = false

    private weak var window: NSWindow?
    private var observers: [NSObjectProtocol] = []

    func attach(to window: NSWindow?) {
        guard let window, window !== self.window else { return }
        detach()
        self.window = window
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignKeyNotification,
            NSWindow.willCloseNotification,
        ]
        observers = names.map { name in
            let closing = name == NSWindow.willCloseNotification
            return center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.update(closing: closing)
                }
            }
        }
        update(closing: false)
    }

    private func update(closing: Bool) {
        guard let window else { return isVisible = false }
        let visible = !closing && window.isVisible && window.occlusionState.contains(.visible)
        if visible != isVisible { isVisible = visible }
    }

    private func detach() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }
}

/// Hands the hosting NSWindow to `onWindow` once the view is installed in it.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = ReaderView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ReaderView: NSView {
        var onWindow: ((NSWindow?) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow?(window)
        }
    }
}

private struct PanelVisibleKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// False while the menu bar panel is hidden; perpetual animations pause on it.
    var panelVisible: Bool {
        get { self[PanelVisibleKey.self] }
        set { self[PanelVisibleKey.self] = newValue }
    }
}
