import SwiftUI

@main
struct ScreenTimeApp: App {
    @StateObject private var tracker: PresenceTracker
    @StateObject private var geminiTracker = GeminiUsageTracker()
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = false
    @AppStorage("typographyStyle") private var typographyStyleRaw = TypographyStyle.roundedMedium.rawValue
    @AppStorage("accentColorHex") private var accentColorHex = DesignTokens.defaultAccentHex
    @AppStorage("accentColorEndHex") private var accentColorEndHex = ""

    private var typographyStyle: TypographyStyle {
        TypographyStyle(rawValue: typographyStyleRaw) ?? .roundedMedium
    }

    init() {
        do {
            let store = try ScreenTimeStore(path: ScreenTimeStore.defaultPath())
            let tracker = PresenceTracker(store: store)
            tracker.start()
            _tracker = StateObject(wrappedValue: tracker)
        } catch {
            print("ScreenTimeStore init failed: \(error)")
            fatalError("Failed to initialize: \(error)")
        }

        try? LoginItemManager.setEnabled(true)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(tracker: tracker, geminiTracker: geminiTracker)
        } label: {
            if showMenuBarIcon {
                Label {
                    Text(TimeFormatting.menuBar(seconds: tracker.state.todaySeconds))
                        .font(typographyStyle.font(size: 13, weight: .medium).monospacedDigit())
                        .tracking(typographyStyle.tracking)
                } icon: {
                    Image(nsImage: MenuBarGlyph.image(startHex: accentColorHex, endHex: accentColorEndHex))
                        .renderingMode(.original)
                }
                .labelStyle(.titleAndIcon)
            } else {
                Text(TimeFormatting.menuBar(seconds: tracker.state.todaySeconds))
                    .font(typographyStyle.font(size: 13, weight: .medium).monospacedDigit())
                    .tracking(typographyStyle.tracking)
            }
        }
        .menuBarExtraStyle(.window)
    }
}
