import AppKit
import SwiftUI

/// The menu bar draws a `MenuBarExtra` label as a monochrome template, which flattens any SwiftUI
/// gradient. A pre-rendered, non-template image keeps its colors.
@MainActor
enum MenuBarGlyph {
    private static var cache: (key: String, image: NSImage)?

    static func image(startHex: String, endHex: String) -> NSImage {
        let key = "\(startHex)|\(endHex)"
        if let cache, cache.key == key { return cache.image }

        let start = Color(hex: startHex)
        let end = endHex.isEmpty ? nil : Color(hex: endHex)
        let renderer = ImageRenderer(
            content: Image(systemName: "timer")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(LinearGradient(
                    colors: [start, end ?? start],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
                .padding(.horizontal, 1)
        )
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2

        let image = renderer.nsImage ?? NSImage()
        image.isTemplate = false
        cache = (key, image)
        return image
    }
}
