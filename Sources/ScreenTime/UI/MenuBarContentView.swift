import AppKit
import SwiftUI

private struct PressScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(DesignTokens.Motion.lensFade, value: configuration.isPressed)
    }
}

struct MenuBarContentView: View {
    @ObservedObject var tracker: PresenceTracker
    @ObservedObject var geminiTracker: GeminiUsageTracker
    @StateObject private var live: LiveSeconds
    @StateObject private var visibility = PanelVisibility()
    @StateObject private var copyFeedback = CopyFeedback()
    @State private var glow = CopyGlowController()
    /// The copy button in panel coordinates; the glow ripples out from its centre.
    @State private var copyButtonFrame: CGRect = .zero
    @State private var showHistory: Bool
    @Namespace private var glass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = false
    @AppStorage(HapticPlayer.enabledKey) private var hapticsEnabled = true
    @AppStorage("typographyStyle") private var typographyStyleRaw = TypographyStyle.roundedMedium.rawValue
    @AppStorage("accentColorHex") private var accentColorHex = DesignTokens.defaultAccentHex
    /// Second accent color for a fusion. Empty means solid.
    @AppStorage("accentColorEndHex") private var accentColorEndHex = ""
    /// Fused accents only: whether heatmap cells still fade pale-to-saturated with hours.
    @AppStorage("accentFusedFades") private var accentFusedFades = true

    init(tracker: PresenceTracker, geminiTracker: GeminiUsageTracker = GeminiUsageTracker(), startsExpanded: Bool = false) {
        self.tracker = tracker
        self.geminiTracker = geminiTracker
        _live = StateObject(wrappedValue: LiveSeconds(tracker: tracker))
        _showHistory = State(initialValue: startsExpanded)
    }

    private var typographyStyle: TypographyStyle {
        TypographyStyle(rawValue: typographyStyleRaw) ?? .roundedMedium
    }

    private var accentColor: Color {
        Color(hex: accentColorHex)
    }

    private var accentEndColor: Color? {
        accentColorEndHex.isEmpty ? nil : Color(hex: accentColorEndHex)
    }

    /// The glass slowly takes on the accent as the day's time builds up (6h = fully warm).
    /// A fused accent drifts from its first color to its second as the day fills.
    private var panelTint: Color {
        let warmth = min(Double(tracker.state.todaySeconds) / (6 * 3600), 1)
        let hue = accentEndColor.map { accentColor.mix(with: $0, by: warmth, in: .perceptual) } ?? accentColor
        return hue.opacity(0.04 + 0.20 * warmth)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
    }

    private var historyWidth: CGFloat {
        DesignTokens.PanelWidth.expanded - DesignTokens.Spacing.lg * 2 - DesignTokens.History.cardPadding * 2
    }

    var body: some View {
        // Small merge distance: only the history button/card should morph, neighbouring cards must stay separate.
        GlassEffectContainer(spacing: 4) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                HeroRow(
                    seconds: live.seconds,
                    typographyStyle: typographyStyle,
                    accent: accentColor,
                    accentEnd: accentEndColor,
                    isCopied: copyFeedback.isCopied,
                    onCopy: copyPrompt,
                    onButtonFrame: { copyButtonFrame = $0 }
                )
                historySection
                settingsCard
                GeminiUsageCardView(
                    tracker: geminiTracker,
                    typographyStyle: typographyStyle,
                    isExpanded: showHistory
                )
            }
            .padding(DesignTokens.Spacing.lg)
            .frame(width: showHistory ? DesignTokens.PanelWidth.expanded : DesignTokens.PanelWidth.compact)
            .coordinateSpace(name: HeroRow.panelSpace)
            .glassEffect(
                .clear.tint(panelTint),
                in: RoundedRectangle(cornerRadius: DesignTokens.Radius.panel, style: .continuous)
            )
            .animation(.smooth(duration: 1.2), value: panelTint)
        }
        .environment(\.panelVisible, visibility.isVisible)
        .background(WindowReader {
            PanelWindowStyle.apply(to: $0)
            visibility.attach(to: $0)
            glow.attach(to: $0)
        })
        .onChange(of: copyFeedback.pulse) { _, _ in playCopyGlow() }
        .onChange(of: visibility.isVisible) { _, visible in
            visible ? panelDidShow() : panelDidHide()
        }
        .onDisappear { panelDidHide() }
    }

    private func panelDidShow() {
        live.start()
        geminiTracker.startLivePolling()
        HapticPlayer.shared.play(.doubleClick, timing: .immediate)
    }

    private func panelDidHide() {
        glow.cancel()
        live.stop()
        geminiTracker.stopLivePolling()
    }

    // MARK: - Pieces

    private func playCopyGlow() {
        glow.play(
            buttonCenter: CGPoint(x: copyButtonFrame.midX, y: copyButtonFrame.midY),
            accent: accentColor,
            accentEnd: accentEndColor,
            reduceMotion: reduceMotion
        )
    }

    private func copyPrompt() {
        guard PromptCopier().copy() else { return }
        HapticPlayer.shared.play(.thud)
        copyFeedback.didCopy()
    }

    private func toggleHistory() {
        let animation: Animation = reduceMotion
            ? DesignTokens.Motion.reduced
            : (showHistory ? DesignTokens.Motion.collapse : DesignTokens.Motion.expand)
        withAnimation(animation) { showHistory.toggle() }
        HapticPlayer.shared.play(showHistory ? .settle : .tick)
    }

    private var historyHeader: some View {
        HStack {
            Text(showHistory ? "History" : "View History")
                .fontWeight(showHistory ? .semibold : .regular)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .rotationEffect(.degrees(showHistory ? 90 : 0))
        }
        .padding(.horizontal, DesignTokens.Spacing.sm)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    /// One glass identity that morphs: a capsule button when closed, a card holding the calendar when open.
    @ViewBuilder
    private var historySection: some View {
        if showHistory {
            VStack(spacing: DesignTokens.Spacing.sm) {
                Button(action: toggleHistory) { historyHeader }
                    .buttonStyle(PressScaleButtonStyle())
                    .frame(height: 28)
                HistoryView(store: tracker.store, todaySeconds: tracker.state.todaySeconds, accent: accentColor, accentEnd: accentEndColor, accentFades: accentFusedFades)
                    .frame(width: historyWidth)
            }
            .padding(DesignTokens.History.cardPadding)
            .glassEffect(.regular, in: cardShape)
            .glassEffectID("history", in: glass)
        } else {
            Button(action: toggleHistory) { historyHeader }
                .buttonStyle(.plain)
                .frame(height: 38)
                .glassEffect(.regular.interactive(), in: Capsule())
                .glassEffectID("history", in: glass)
        }
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Toggle("Show Icon in Menu Bar", isOn: $showMenuBarIcon)
                .onChange(of: showMenuBarIcon) { HapticPlayer.shared.play(.click) }

            Toggle("Haptics", isOn: $hapticsEnabled)
                .onChange(of: hapticsEnabled) { _, on in
                    if on { HapticPlayer.shared.play(.click) }
                }

            Picker("Typography", selection: $typographyStyleRaw) {
                ForEach(TypographyStyle.allCases) { style in
                    Text(style.label).tag(style.rawValue)
                }
            }
            .pickerStyle(.menu)

            AccentSwatchRow(startHex: $accentColorHex, endHex: $accentColorEndHex, fadesWithIntensity: $accentFusedFades)
        }
        .padding(DesignTokens.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: cardShape)
    }
}

/// The timer line: icon, running time, and the copy button at the trailing edge.
struct HeroRow: View {
    let seconds: Int
    let typographyStyle: TypographyStyle
    let accent: Color
    let accentEnd: Color?
    let isCopied: Bool
    let onCopy: () -> Void
    var onButtonFrame: (CGRect) -> Void = { _ in }

    /// Named space on the panel's outer frame, so the button's frame is in panel coordinates.
    static let panelSpace = "panel"

    var body: some View {
        // Spacing 0 outside: a spacing-8 HStack would add 8 pt either side of the Spacer, and at the
        // compact width the longest time ("23h 59m :59") has no room to spare.
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.sm) {
                Image(systemName: "timer")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(DesignTokens.gradient(from: accent, to: accentEnd))
                    .animation(DesignTokens.Motion.recolor, value: accent)
                    .animation(DesignTokens.Motion.recolor, value: accentEnd)
                    .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + d.height * 0.1 }

                FluidNumberText(
                    text: TimeFormatting.format(seconds: seconds),
                    font: typographyStyle.font(size: 28, weight: .semibold).monospacedDigit(),
                    tracking: typographyStyle.tracking
                )

                Text(TimeFormatting.secondsSuffix(seconds: seconds))
                    .font(typographyStyle.font(size: 15, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            // Centre the disc on the number's cap height rather than its baseline.
            CopyPromptButton(isCopied: isCopied, accent: accent, accentEnd: accentEnd, action: onCopy)
                .padding(.trailing, -6)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.panelSpace)) } action: { onButtonFrame($0) }
                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 10 }
        }
        .padding(.horizontal, DesignTokens.Spacing.sm)
    }
}
