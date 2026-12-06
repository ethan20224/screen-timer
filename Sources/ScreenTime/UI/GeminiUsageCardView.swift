import AppKit
import SwiftUI

/// Bottom Liquid Glass Gemini quota chamber inside the ScreenTime popover.
/// Shares ScreenTime's exact geometry, typography, and expansion spring while shifting
/// atmosphere into Google's AI-Era Luminous Smoked Lens with hue-shifted energy bars.
struct GeminiUsageCardView: View {
    @ObservedObject var tracker: GeminiUsageTracker
    let typographyStyle: TypographyStyle
    let isExpanded: Bool

    @AppStorage("geminiShowsRemaining") private var showsRemaining = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.panelVisible) private var panelVisible

    @State private var hoveredBucket: HoveredBucket?
    @State private var lensBucket: HoveredBucket?
    @State private var lensFrame: CGRect = .zero
    @State private var lensSize = CGSize(width: 180, height: 52)
    @State private var lensVisible = false
    @State private var cardWidth: CGFloat = 228
    @State private var dwellTask: Task<Void, Never>?
    @State private var hideTask: Task<Void, Never>?
    @State private var hasAppeared = false
    /// When the user last asked for a refresh. An answer arriving later than the window is not theirs.
    @State private var manualRefreshStartedAt: Date?

    private static let cardSpace = "geminiCardSpace"
    private static let manualRefreshWindow: TimeInterval = 20

    private enum HoveredBucket: Equatable {
        case fiveHour
        case weekly
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
    }

    private var dominantTone: GeminiEnergyTone {
        tracker.snapshot?.dominantTone ?? .calm
    }

    private var dominantPalette: GeminiDesignTokens.EnergyPalette {
        GeminiDesignTokens.palette(for: dominantTone, scheme: colorScheme)
    }

    var body: some View {
        // Countdowns tick while the panel is open; hidden, an hourly tick costs nothing.
        TimelineView(.periodic(from: .now, by: panelVisible ? 15 : 3600)) { context in
            let now = context.date
            ZStack(alignment: .topLeading) {
                cardContent(now: now)
                hoverLens(now: now)
            }
            .coordinateSpace(name: Self.cardSpace)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cardWidth = $0 }
        }
        .onAppear {
            if !hasAppeared {
                withAnimation(reduceMotion ? nil : GeminiDesignTokens.Motion.barFill) {
                    hasAppeared = true
                }
            }
        }
        .onDisappear {
            hideLens(immediately: true)
        }
        .onChange(of: tracker.isRefreshing) { wasRefreshing, isRefreshing in
            guard wasRefreshing, !isRefreshing, let started = manualRefreshStartedAt else { return }
            manualRefreshStartedAt = nil
            // Only an answer the user asked for buzzes; a background poll finishing never does.
            guard Date().timeIntervalSince(started) < Self.manualRefreshWindow else { return }
            HapticPlayer.shared.play(tracker.errorMessage == nil ? .thud : .nope)
        }
    }

    private func startManualRefresh() {
        manualRefreshStartedAt = Date()
        tracker.triggerManualRefresh()
    }

    // MARK: - Card Shell

    private func cardContent(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow(now: now)

            if let snapshot = tracker.snapshot {
                metricsBody(snapshot: snapshot, now: now)
            } else if let errorMessage = tracker.errorMessage, !tracker.isRefreshing {
                emptyErrorState(message: errorMessage)
            } else {
                loadingSkeleton
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.top, 11)
        .padding(.bottom, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { smokedLensBackground }
        .clipShape(cardShape)
        .glassEffect(.regular, in: cardShape)
        .overlay {
            PrismaticRimOverlay(
                shape: cardShape,
                tone: dominantTone,
                isRefreshing: tracker.isRefreshing,
                colorScheme: colorScheme,
                reduceMotion: reduceMotion
            )
            .allowsHitTesting(false)
        }
        .animation(reduceMotion ? DesignTokens.Motion.reduced : GeminiDesignTokens.Motion.modeFlip, value: showsRemaining)
    }

    /// Smoked optical veil + subtle ambient bottom caustic + stippled dot-matrix rim halo.
    private var smokedLensBackground: some View {
        ZStack {
            GeminiDesignTokens.Surface.veilGradient(scheme: colorScheme)

            RadialGradient(
                colors: [
                    dominantPalette.rimHalo.opacity(colorScheme == .dark ? 0.19 : 0.14),
                    dominantPalette.rimHalo.opacity(colorScheme == .dark ? 0.06 : 0.04),
                    .clear,
                ],
                center: UnitPoint(x: 0.5, y: 1.08),
                startRadius: 4,
                endRadius: isExpanded ? 190 : 140
            )
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: dominantTone)

            DottedCausticHalo(
                cornerRadius: DesignTokens.Radius.card,
                tint: dominantPalette.rimHalo,
                intensity: tracker.isRefreshing
                    ? (colorScheme == .dark ? 0.62 : 0.34)
                    : (colorScheme == .dark ? 0.44 : 0.24)
            )
            .animation(reduceMotion ? nil : GeminiDesignTokens.Motion.rimFade, value: tracker.isRefreshing)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Header

    private func headerRow(now: Date) -> some View {
        HStack(spacing: 6) {
            GeminiSparkleMark()
                .frame(width: 13, height: 13)

            Text("Gemini")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GeminiDesignTokens.Surface.primaryInk(scheme: colorScheme))

            Spacer(minLength: 6)

            HStack(spacing: 4) {
                statusWhisper(now: now)
                    .fixedSize()

                GeminiRefreshButton(
                    isRefreshing: tracker.isRefreshing,
                    colorScheme: colorScheme,
                    reduceMotion: reduceMotion,
                    action: { startManualRefresh() }
                )
            }
            .padding(.trailing, -5)
        }
    }

    @ViewBuilder
    private func statusWhisper(now: Date) -> some View {
        if tracker.isRefreshing {
            Text("Updating")
                .font(.caption2.weight(.medium))
                .foregroundStyle(dominantPalette.badgeTint)
                .transition(.opacity)
        } else if tracker.errorMessage != nil, tracker.snapshot != nil {
            Text("Offline")
                .font(.caption2.weight(.medium))
                .foregroundStyle(GeminiDesignTokens.palette(for: .warm, scheme: colorScheme).badgeTint)
                .help(tracker.errorMessage ?? "Couldn't refresh right now")
                .transition(.opacity)
        } else if let snapshot = tracker.snapshot {
            Text(GeminiResetFormatting.updatedAgo(fetchedAt: snapshot.fetchedAt, now: now))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(GeminiDesignTokens.Surface.tertiaryInk(scheme: colorScheme))
                .transition(.opacity)
        }
    }

    // MARK: - Metrics (Compact Stacked <-> Expanded Side-by-Side)

    private func metricsBody(snapshot: GeminiUsageSnapshot, now: Date) -> some View {
        let layout = isExpanded
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 14))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 11))

        return layout {
            fiveHourBlock(snapshot: snapshot, now: now)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isExpanded {
                Rectangle()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08))
                    .frame(width: 0.5)
                    .padding(.vertical, 2)
            }

            weeklyBlock(snapshot: snapshot, now: now)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func fiveHourBlock(snapshot: GeminiUsageSnapshot, now: Date) -> some View {
        let bucket = snapshot.fiveHour
        let countdown = GeminiResetFormatting.fiveHourCountdown(resetDate: bucket.resetTime, now: now)
        let clock = GeminiResetFormatting.fiveHourClock(resetDate: bucket.resetTime)
        let fraction = hasAppeared ? bucket.displayFraction(showsRemaining: showsRemaining) : 0

        return VStack(alignment: .leading, spacing: isExpanded ? 6 : 5) {
            if isExpanded {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("5-Hour")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(GeminiDesignTokens.Surface.secondaryInk(scheme: colorScheme))
                    Spacer(minLength: 4)
                    if bucket.isDisabled {
                        Text("Paused")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(GeminiDesignTokens.palette(for: .critical, scheme: colorScheme).badgeTint)
                    } else if let countdown {
                        Text(countdown)
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(GeminiDesignTokens.Surface.primaryInk(scheme: colorScheme))
                    }
                }

                if bucket.isDisabled {
                    Text("Limit hit")
                        .font(typographyStyle.font(size: 17, weight: .semibold))
                        .foregroundStyle(GeminiDesignTokens.palette(for: .critical, scheme: colorScheme).badgeTint)
                        .lineLimit(1)
                        .frame(height: 26, alignment: .leading)
                } else {
                    percentageToggleButton(percent: bucket.displayPercent(showsRemaining: showsRemaining), size: 22)
                }

                EnergyUsageBar(
                    fraction: bucket.isDisabled ? 0 : fraction,
                    tone: bucket.tone,
                    height: 7,
                    isDisabled: bucket.isDisabled,
                    colorScheme: colorScheme,
                    reduceMotion: reduceMotion
                )
                .modifier(BarHoverAnchor(space: Self.cardSpace, isHovered: hoveredBucket == .fiveHour) { hovering, frame in
                    handleBarHover(.fiveHour, hovering: hovering, frame: frame)
                })

                Text(expandedFiveHourCaption(bucket: bucket, clock: clock))
                    .font(.caption2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(GeminiDesignTokens.Surface.tertiaryInk(scheme: colorScheme))
            } else {
                Text("5-Hour")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(GeminiDesignTokens.Surface.secondaryInk(scheme: colorScheme))

                HStack(alignment: .bottom, spacing: 6) {
                    if bucket.isDisabled {
                        Text("Paused")
                            .font(typographyStyle.font(size: 19, weight: .semibold))
                            .foregroundStyle(GeminiDesignTokens.palette(for: .critical, scheme: colorScheme).badgeTint)
                            .lineLimit(1)
                    } else {
                        percentageToggleButton(percent: bucket.displayPercent(showsRemaining: showsRemaining), size: 25)
                    }

                    Spacer(minLength: 4)

                    compactFiveHourReset(bucket: bucket, countdown: countdown, clock: clock)
                }

                EnergyUsageBar(
                    fraction: bucket.isDisabled ? 0 : fraction,
                    tone: bucket.tone,
                    height: 8,
                    isDisabled: bucket.isDisabled,
                    colorScheme: colorScheme,
                    reduceMotion: reduceMotion
                )
                .modifier(BarHoverAnchor(space: Self.cardSpace, isHovered: hoveredBucket == .fiveHour) { hovering, frame in
                    handleBarHover(.fiveHour, hovering: hovering, frame: frame)
                })
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(fiveHourAccessibilityLabel(bucket: bucket, countdown: countdown, clock: clock))
    }

    private func weeklyBlock(snapshot: GeminiUsageSnapshot, now: Date) -> some View {
        let bucket = snapshot.weekly
        let countdown = GeminiResetFormatting.weeklyCountdown(resetDate: bucket.resetTime, now: now)
        let clock = GeminiResetFormatting.weeklyClock(resetDate: bucket.resetTime)
        let fraction = hasAppeared ? bucket.displayFraction(showsRemaining: showsRemaining) : 0

        return VStack(alignment: .leading, spacing: isExpanded ? 6 : 5) {
            if isExpanded {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("Weekly")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(GeminiDesignTokens.Surface.secondaryInk(scheme: colorScheme))
                    Spacer(minLength: 4)
                    if let countdown {
                        Text(countdown)
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(GeminiDesignTokens.Surface.primaryInk(scheme: colorScheme))
                    }
                }

                percentageToggleButton(percent: bucket.displayPercent(showsRemaining: showsRemaining), size: 22)

                EnergyUsageBar(
                    fraction: fraction,
                    tone: bucket.tone,
                    height: 7,
                    isDisabled: false,
                    colorScheme: colorScheme,
                    reduceMotion: reduceMotion
                )
                .modifier(BarHoverAnchor(space: Self.cardSpace, isHovered: hoveredBucket == .weekly) { hovering, frame in
                    handleBarHover(.weekly, hovering: hovering, frame: frame)
                })

                Text(expandedWeeklyCaption(bucket: bucket, clock: clock))
                    .font(.caption2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(GeminiDesignTokens.Surface.tertiaryInk(scheme: colorScheme))
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text("Weekly")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(GeminiDesignTokens.Surface.secondaryInk(scheme: colorScheme))
                    Spacer(minLength: 4)
                    percentageToggleButton(percent: bucket.displayPercent(showsRemaining: showsRemaining), size: 13, compactInline: true)
                }

                EnergyUsageBar(
                    fraction: fraction,
                    tone: bucket.tone,
                    height: 5.5,
                    isDisabled: false,
                    colorScheme: colorScheme,
                    reduceMotion: reduceMotion
                )
                .modifier(BarHoverAnchor(space: Self.cardSpace, isHovered: hoveredBucket == .weekly) { hovering, frame in
                    handleBarHover(.weekly, hovering: hovering, frame: frame)
                })

                Text(compactWeeklyCaption(bucket: bucket, countdown: countdown, clock: clock))
                    .font(.caption2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(GeminiDesignTokens.Surface.tertiaryInk(scheme: colorScheme))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(weeklyAccessibilityLabel(bucket: bucket, countdown: countdown, clock: clock))
    }

    // MARK: - Percentage Mode Flip Control

    private func percentageToggleButton(percent: Int, size: CGFloat, compactInline: Bool = false) -> some View {
        Button {
            HapticPlayer.shared.play(.thud)
            withAnimation(reduceMotion ? DesignTokens.Motion.reduced : GeminiDesignTokens.Motion.modeFlip) {
                showsRemaining.toggle()
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: compactInline ? 3 : 4) {
                FluidNumberText(
                    text: "\(percent)%",
                    font: typographyStyle.font(size: size, weight: .semibold).monospacedDigit(),
                    tracking: typographyStyle.tracking
                )
                .foregroundStyle(GeminiDesignTokens.Surface.primaryInk(scheme: colorScheme))

                Text(showsRemaining ? "left" : "used")
                    .font(.system(size: compactInline ? 10 : 11, weight: .medium))
                    .foregroundStyle(GeminiDesignTokens.Surface.tertiaryInk(scheme: colorScheme))
            }
            .padding(.horizontal, compactInline ? 4 : 5)
            .padding(.vertical, 1)
            .padding(.leading, compactInline ? -4 : -5)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(GeminiModeFlipButtonStyle(colorScheme: colorScheme))
        .help(showsRemaining ? "Showing remaining quota — click to show % used" : "Showing % used — click to show remaining quota")
    }

    // MARK: - Reset Copy Helpers

    @ViewBuilder
    private func compactFiveHourReset(bucket: GeminiBucket, countdown: String?, clock: String?) -> some View {
        if bucket.isDisabled {
            Text("Weekly limit hit")
                .font(.caption2.weight(.medium))
                .foregroundStyle(GeminiDesignTokens.Surface.secondaryInk(scheme: colorScheme))
                .lineLimit(1)
        } else if let countdown, let clock {
            VStack(alignment: .trailing, spacing: 1) {
                Text("Resets in \(countdown)")
                    .font(.caption2.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(GeminiDesignTokens.Surface.primaryInk(scheme: colorScheme))
                Text(clock)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(GeminiDesignTokens.Surface.tertiaryInk(scheme: colorScheme))
            }
        } else {
            Text("No active window")
                .font(.caption2)
                .foregroundStyle(GeminiDesignTokens.Surface.tertiaryInk(scheme: colorScheme))
        }
    }

    private func expandedFiveHourCaption(bucket: GeminiBucket, clock: String?) -> String {
        if bucket.isDisabled { return "Weekly cap reached" }
        if let clock { return "Resets at \(clock)" }
        return "No active window"
    }

    private func expandedWeeklyCaption(bucket: GeminiBucket, clock: String?) -> String {
        if let clock { return "Resets \(clock)" }
        return bucket.isFreshUnused ? "Fresh weekly cycle" : "Reset pending"
    }

    private func compactWeeklyCaption(bucket: GeminiBucket, countdown: String?, clock: String?) -> String {
        if let countdown, let clock {
            return "Resets in \(countdown) · \(clock)"
        }
        if let countdown {
            return "Resets in \(countdown)"
        }
        return bucket.isFreshUnused ? "No active weekly window" : "Reset time unavailable"
    }

    private func fiveHourAccessibilityLabel(bucket: GeminiBucket, countdown: String?, clock: String?) -> String {
        if bucket.isDisabled {
            return "Gemini 5-hour limit paused because weekly limit is reached"
        }
        let metric = showsRemaining ? "\(bucket.remainingPercent) percent remaining" : "\(bucket.usedPercent) percent used"
        if let countdown, let clock {
            return "Gemini 5-hour limit, \(metric), resets in \(countdown) at \(clock)"
        }
        return "Gemini 5-hour limit, \(metric)"
    }

    private func weeklyAccessibilityLabel(bucket: GeminiBucket, countdown: String?, clock: String?) -> String {
        let metric = showsRemaining ? "\(bucket.remainingPercent) percent remaining" : "\(bucket.usedPercent) percent used"
        if let countdown, let clock {
            return "Gemini weekly limit, \(metric), resets in \(countdown), \(clock)"
        }
        return "Gemini weekly limit, \(metric)"
    }

    // MARK: - Loading & Error States

    private var loadingSkeleton: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(GeminiDesignTokens.Surface.trackFill(scheme: colorScheme))
                    .frame(width: 58, height: 22)
                Spacer()
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(GeminiDesignTokens.Surface.trackFill(scheme: colorScheme))
                    .frame(width: 74, height: 14)
            }

            Capsule()
                .fill(GeminiDesignTokens.Surface.trackFill(scheme: colorScheme))
                .frame(height: 8)

            Capsule()
                .fill(GeminiDesignTokens.Surface.trackFill(scheme: colorScheme))
                .frame(height: 5.5)
                .opacity(0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading Gemini usage")
    }

    private func emptyErrorState(message: String) -> some View {
        HStack(spacing: 10) {
            Text(message)
                .font(.caption)
                .foregroundStyle(GeminiDesignTokens.Surface.secondaryInk(scheme: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Button("Retry") {
                HapticPlayer.shared.play(.tick, timing: .immediate)
                startManualRefresh()
            }
            .buttonStyle(.plain)
            .font(.caption.weight(.medium))
            .foregroundStyle(GeminiDesignTokens.Surface.primaryInk(scheme: colorScheme))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(GeminiDesignTokens.Surface.trackFill(scheme: colorScheme)))
            .overlay(Capsule().strokeBorder(GeminiDesignTokens.Surface.trackStroke(scheme: colorScheme), lineWidth: 0.5))
        }
        .padding(.vertical, 4)
    }

    // MARK: - Hover Glass Lens

    @ViewBuilder
    private func hoverLens(now: Date) -> some View {
        if let active = lensBucket, let snapshot = tracker.snapshot {
            let bucket = active == .fiveHour ? snapshot.fiveHour : snapshot.weekly
            let placement = lensPlacement
            let resetLine = GeminiResetFormatting.fullResetDetail(resetDate: bucket.resetTime, now: now)

            VStack(alignment: .leading, spacing: 2) {
                if bucket.isDisabled {
                    Text("Weekly limit reached")
                        .font(.caption.weight(.semibold))
                } else {
                    Text("\(bucket.exactUsedText) used · \(bucket.exactRemainingText) left")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }
                if let resetLine {
                    Text(resetLine)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Text(snapshot.modelsSummary)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: max(180, cardWidth - 20), alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .fixedSize(horizontal: false, vertical: true)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.lens, style: .continuous))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { lensSize = $0 }
            .scaleEffect(lensVisible || reduceMotion ? 1 : 0.94, anchor: .bottom)
            .opacity(lensVisible ? 1 : 0)
            .offset(x: placement.x, y: placement.y)
            .allowsHitTesting(false)
        }
    }

    private var lensPlacement: CGPoint {
        let gap: CGFloat = 8
        let idealX = lensFrame.midX - lensSize.width / 2
        let clampedX = min(max(idealX, 6), max(cardWidth - lensSize.width - 6, 6))
        let y = lensFrame.minY - lensSize.height - gap
        return CGPoint(x: clampedX, y: y)
    }

    private func handleBarHover(_ bucket: HoveredBucket, hovering: Bool, frame: CGRect) {
        if hovering {
            hoveredBucket = bucket
            hideTask?.cancel()
            if lensVisible {
                withAnimation(reduceMotion ? nil : DesignTokens.Motion.lens) {
                    lensBucket = bucket
                    lensFrame = frame
                }
                return
            }
            dwellTask?.cancel()
            dwellTask = Task {
                try? await Task.sleep(for: GeminiDesignTokens.Motion.hoverDwell)
                guard !Task.isCancelled, hoveredBucket == bucket else { return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    lensBucket = bucket
                    lensFrame = frame
                }
                withAnimation(DesignTokens.Motion.lensFade) {
                    lensVisible = true
                }
            }
        } else if hoveredBucket == bucket {
            dwellTask?.cancel()
            hoveredBucket = nil
            hideLens(immediately: false)
        }
    }

    private func hideLens(immediately: Bool) {
        dwellTask?.cancel()
        hideTask?.cancel()
        if immediately {
            hoveredBucket = nil
            withAnimation(DesignTokens.Motion.lensFade) {
                lensVisible = false
            }
            return
        }
        hideTask = Task {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled, hoveredBucket == nil else { return }
            withAnimation(DesignTokens.Motion.lensFade) {
                lensVisible = false
            }
        }
    }
}

// MARK: - Hover Frame Reader

private struct BarHoverAnchor: ViewModifier {
    let space: String
    let isHovered: Bool
    let onHoverChange: (Bool, CGRect) -> Void

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle().inset(by: -4))
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onChange(of: isHovered) { _, hovering in
                            if hovering {
                                onHoverChange(true, proxy.frame(in: .named(space)))
                            }
                        }
                        .onHover { hovering in
                            onHoverChange(hovering, proxy.frame(in: .named(space)))
                        }
                }
            }
    }
}

// MARK: - Directional Energy Usage Bar

private struct EnergyUsageBar: View {
    let fraction: Double
    let tone: GeminiEnergyTone
    let height: CGFloat
    let isDisabled: Bool
    let colorScheme: ColorScheme
    let reduceMotion: Bool

    private var clamped: Double {
        fraction.isFinite ? min(1, max(0, fraction)) : 0
    }

    private var palette: GeminiDesignTokens.EnergyPalette {
        GeminiDesignTokens.palette(for: tone, scheme: colorScheme)
    }

    var body: some View {
        Capsule()
            .fill(GeminiDesignTokens.Surface.trackFill(scheme: colorScheme))
            .frame(height: height)
            .overlay {
                Capsule()
                    .strokeBorder(GeminiDesignTokens.Surface.trackStroke(scheme: colorScheme), lineWidth: 0.5)
            }
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    if !isDisabled && clamped > 0.002 {
                        let fillWidth = max(height, geo.size.width * clamped)
                        ZStack(alignment: .trailing) {
                            // Directional energy beam: diffused tail -> vibrant body -> hue-shifted leading edge.
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        stops: [
                                            .init(color: palette.tail.opacity(colorScheme == .dark ? 0.52 : 0.72), location: 0.0),
                                            .init(color: palette.body.opacity(0.92), location: 0.65),
                                            .init(color: palette.leadingEdge, location: 0.94),
                                            .init(color: palette.tipHighlight, location: 1.0),
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .overlay {
                                    // Crisp upper light catch inside the filled capsule.
                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: [.white.opacity(colorScheme == .dark ? 0.34 : 0.42), .clear],
                                                startPoint: .top,
                                                endPoint: .center
                                            )
                                        )
                                }

                            // Concentrated leading crest so the eye locks onto the exact value immediately.
                            Capsule()
                                .fill(
                                    colorScheme == .dark
                                        ? palette.tipHighlight.opacity(0.85)
                                        : Color.white.opacity(0.55)
                                )
                                .frame(width: min(3, max(2, height * 0.34)), height: max(2, height - 2))
                                .padding(.trailing, 1)
                        }
                        .frame(width: fillWidth, height: height)
                        .shadow(
                            color: palette.leadingEdge.opacity(colorScheme == .dark ? 0.48 : 0.22),
                            radius: colorScheme == .dark ? 5 : 2.5,
                            x: 1,
                            y: 0
                        )
                        .animation(reduceMotion ? DesignTokens.Motion.reduced : GeminiDesignTokens.Motion.barFill, value: clamped)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: tone)
                    }
                }
            }
    }
}

// MARK: - Subtle Stippled Dot-Matrix Caustic Halo (Analytical Rounded-Rect Perimeter)

/// Renders fine micro-dots hugging the lower curved perimeter of the card,
/// inspired by Google's AI-Era optical caustic rim lighting. Static at rest (0% idle CPU).
private struct DottedCausticHalo: View {
    let cornerRadius: CGFloat
    let tint: Color
    let intensity: Double

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            guard size.width > 20, size.height > 20 else { return }
            let pitch: CGFloat = 4.2
            let bandDepth: CGFloat = 20
            let yStart = max(0, size.height - cornerRadius - bandDepth)
            let halfW = size.width * 0.5
            let halfH = size.height * 0.5
            let r = min(cornerRadius, min(halfW, halfH))
            let innerHalfW = halfW - r
            let innerHalfH = halfH - r

            var row = 0
            var y = yStart
            while y <= size.height {
                let xOffset: CGFloat = (row % 2 == 0) ? 0 : pitch * 0.5
                var x = xOffset
                while x <= size.width {
                    // Signed distance inside the rounded-rectangle boundary (0 right on the edge).
                    let px = abs(x - halfW) - innerHalfW
                    let py = abs(y - halfH) - innerHalfH
                    let outsideDist = hypot(max(px, 0), max(py, 0))
                    let insideDist = min(max(px, py), 0)
                    let signedDist = outsideDist + insideDist - r
                    let distFromEdge = -signedDist

                    if distFromEdge >= 0.6 && distFromEdge <= bandDepth {
                        // Restrict glow organically to the bottom rim & lower rounded corners.
                        let verticalWeight = max(0, min(1, (y - (size.height - cornerRadius - 10)) / (cornerRadius + 10)))
                        let edgeFalloff = pow(1.0 - (distFromEdge / bandDepth), 2.15)
                        let alpha = edgeFalloff * pow(verticalWeight, 1.45) * intensity
                        if alpha > 0.018 {
                            let dotRadius = 0.62 + 0.58 * edgeFalloff
                            let rect = CGRect(x: x - dotRadius, y: y - dotRadius, width: dotRadius * 2, height: dotRadius * 2)
                            context.fill(Path(ellipseIn: rect), with: .color(tint.opacity(alpha)))
                        }
                    }
                    x += pitch
                }
                y += pitch * 0.88
                row += 1
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Edge Light & Active Prismatic Refresh Ribbon

private struct PrismaticRimOverlay: View {
    let shape: RoundedRectangle
    let tone: GeminiEnergyTone
    let isRefreshing: Bool
    let colorScheme: ColorScheme
    let reduceMotion: Bool
    @Environment(\.panelVisible) private var panelVisible

    private var palette: GeminiDesignTokens.EnergyPalette {
        GeminiDesignTokens.palette(for: tone, scheme: colorScheme)
    }

    var body: some View {
        ZStack {
            // Calm resting rim: Apple specular top edge blending softly into Gemini bottom horizon glow.
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: GeminiDesignTokens.Surface.topSpecularStroke(scheme: colorScheme), location: 0.0),
                            .init(color: Color.white.opacity(colorScheme == .dark ? 0.06 : 0.20), location: 0.48),
                            .init(color: palette.rimHalo.opacity(colorScheme == .dark ? 0.58 : 0.42), location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )

            // Subtle inner lower-lip optical bloom.
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.58),
                            .init(color: palette.rimHalo.opacity(colorScheme == .dark ? 0.45 : 0.22), location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 2.4
                )
                .blur(radius: 3.5)
                .clipShape(shape)

            // Active four-color prismatic light ribbon: steps forward only while fetching, then recedes.
            if isRefreshing {
                if reduceMotion {
                    shape
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color(hex: "4285F4"), Color(hex: "38D6FF"), Color(hex: "FABB05"), Color(hex: "EA4335")],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            lineWidth: 1.4
                        )
                        .opacity(0.8)
                        .transition(.opacity)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !panelVisible)) { context in
                        let angle = Angle.degrees(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.2) / 2.2 * 360)
                        let gradient = AngularGradient(
                            gradient: Gradient(stops: GeminiDesignTokens.prismaticStops),
                            center: .center,
                            angle: angle
                        )
                        ZStack {
                            shape
                                .strokeBorder(gradient, lineWidth: 1.5)
                            shape
                                .strokeBorder(gradient, lineWidth: 3.2)
                                .blur(radius: 4)
                                .opacity(colorScheme == .dark ? 0.78 : 0.48)
                                .clipShape(shape)
                        }
                    }
                    .transition(.opacity)
                }
            }
        }
        .animation(GeminiDesignTokens.Motion.rimFade, value: isRefreshing)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: tone)
    }
}

// MARK: - Gemini 4-Point Sparkle Mark (Negative Space of Four Adjoining Circles)

private struct GeminiSparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let midX = rect.midX
        let midY = rect.midY
        var path = Path()
        path.move(to: CGPoint(x: midX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: midY), control: CGPoint(x: midX, y: midY))
        path.addQuadCurve(to: CGPoint(x: midX, y: rect.maxY), control: CGPoint(x: midX, y: midY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: midY), control: CGPoint(x: midX, y: midY))
        path.addQuadCurve(to: CGPoint(x: midX, y: rect.minY), control: CGPoint(x: midX, y: midY))
        path.closeSubpath()
        return path
    }
}

private struct GeminiSparkleMark: View {
    var body: some View {
        GeminiSparkleShape()
            .fill(
                AngularGradient(
                    colors: GeminiDesignTokens.sparkleColors,
                    center: .center,
                    angle: .degrees(-35)
                )
            )
            .shadow(color: Color(hex: "4285F4").opacity(0.35), radius: 2.5, x: 0, y: 0.5)
            .accessibilityHidden(true)
    }
}

// MARK: - Tactile Refresh Button (Spin & Smooth Settle)

private struct GeminiRefreshButton: View {
    let isRefreshing: Bool
    let colorScheme: ColorScheme
    let reduceMotion: Bool
    let action: () -> Void

    @State private var isHovered = false
    @State private var rotation: Double = 0
    @State private var spinTask: Task<Void, Never>?

    var body: some View {
        Button {
            HapticPlayer.shared.play(.tick, timing: .immediate)
            action()
        } label: {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(
                    isHovered || isRefreshing
                        ? GeminiDesignTokens.Surface.primaryInk(scheme: colorScheme)
                        : GeminiDesignTokens.Surface.secondaryInk(scheme: colorScheme)
                )
                .rotationEffect(.degrees(reduceMotion ? 0 : rotation))
                .frame(width: 22, height: 22)
                .background(
                    Circle()
                        .fill(Color.primary.opacity(isHovered ? 0.10 : 0))
                )
                .contentShape(Circle())
        }
        .buttonStyle(GeminiIconPressStyle())
        .disabled(isRefreshing)
        .onHover { hovering in
            withAnimation(DesignTokens.Motion.hover) { isHovered = hovering }
        }
        .help("Refresh Gemini usage")
        .accessibilityLabel("Refresh Gemini usage")
        .onChange(of: isRefreshing) { _, refreshing in
            guard !reduceMotion else { return }
            if refreshing {
                startSpinning()
            } else {
                settleSpin()
            }
        }
        .onDisappear {
            spinTask?.cancel()
            spinTask = nil
        }
    }

    private func startSpinning() {
        spinTask?.cancel()
        spinTask = Task {
            while !Task.isCancelled {
                withAnimation(.linear(duration: 0.65)) {
                    rotation += 360
                }
                try? await Task.sleep(for: .milliseconds(650))
            }
        }
    }

    private func settleSpin() {
        spinTask?.cancel()
        spinTask = nil
        let target = ceil(rotation / 360.0) * 360.0
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            rotation = target
        }
    }
}

private struct GeminiIconPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.90 : 1)
            .animation(GeminiDesignTokens.Motion.press, value: configuration.isPressed)
    }
}

private struct GeminiModeFlipButtonStyle: ButtonStyle {
    let colorScheme: ColorScheme

    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, colorScheme: colorScheme)
    }

    private struct BodyView: View {
        let configuration: Configuration
        let colorScheme: ColorScheme
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(isHovered ? 0.08 : 0)
                                : Color.black.opacity(isHovered ? 0.06 : 0)
                        )
                )
                .scaleEffect(configuration.isPressed ? 0.96 : 1)
                .animation(GeminiDesignTokens.Motion.press, value: configuration.isPressed)
                .animation(DesignTokens.Motion.hover, value: isHovered)
                .onHover { isHovered = $0 }
        }
    }
}
