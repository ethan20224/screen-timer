import AppKit
import Observation
import SwiftUI

struct HistoryView: View {
    let store: ScreenTimeStore
    let todaySeconds: Int
    var accent: Color = DesignTokens.accent
    /// Second accent color; heavier days blend towards it. `nil` keeps the heatmap a single hue.
    var accentEnd: Color?
    /// Fused accents only: `false` shows every active day at full strength, hue alone carrying the hours.
    var accentFades: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @State private var storedDays: [String: Int] = [:]
    @State private var sections: [MonthSection] = []
    /// Month currently at the top, for the month-change haptic. A reference box: it is never read while rendering.
    @State private var topMonth = TopMonthBox()

    // Hover lens. Keyed by day, not by cell: a cell's equality includes seconds, which changes every tick.
    @State private var hoveredKey: String?
    @State private var lensCell: DayCell?
    @State private var lensFrame: CGRect = .zero
    @State private var lensVisible = false
    @State private var viewportWidth: CGFloat = 0
    @State private var hideTask: Task<Void, Never>?

    // Lens gating. The first lens waits for the cursor to rest; scrolling slides cells under a still
    // cursor and fires hover on each, so after a scroll the lens stays off until the cursor really moves.
    @State private var dwellTask: Task<Void, Never>?
    @State private var gate = LensGate()
    /// Latest cursor position in the viewport. A reference box so tracking it never re-renders the grid.
    @State private var pointer = PointerBox()
    @State private var dismissTask: Task<Void, Never>?
    @State private var removeTask: Task<Void, Never>?
    @State private var pendingLens: (cell: DayCell, frame: CGRect)?

    private static let viewportSpace = "historyViewport"
    private static let weekdayLabels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    private static let fullDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEE d MMMM yyyy")
        return formatter
    }()

    var body: some View {
        GlassEffectContainer(spacing: DesignTokens.Spacing.sm) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text("\(TimeFormatting.format(seconds: HistoryLayout.allTimeSeconds(days: mergedDays()))) tracked in total")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                weekdayHeader

                ZStack(alignment: .topLeading) {
                    scroller
                    if let cell = lensCell {
                        HoverLens(
                            cell: cell,
                            month: monthSection(for: cell),
                            visible: lensVisible,
                            pointer: pointer,
                            viewportWidth: viewportWidth,
                            reduceMotion: reduceMotion
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.monthHeader, style: .continuous))
                .coordinateSpace(name: Self.viewportSpace)
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        pointer.location = location
                        cursorMoved()
                        scheduleDismissCheck()
                    case .ended:
                        // Cursor left the calendar entirely.
                        hideLens(immediately: true)
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
                .frame(height: DesignTokens.History.scrollHeight)
            }
        }
        .onAppear { rebuild() }
        .onDisappear { hideLens(immediately: true) }
        .onChange(of: todaySeconds) { rebuild() }
    }

    // MARK: - Data

    private func mergedDays() -> [String: Int] {
        var days = storedDays
        days[DayKey.forDate(Date())] = todaySeconds
        return days
    }

    private func rebuild() {
        storedDays = store.allDays()
        sections = HistoryLayout.months(days: mergedDays(), today: Date())
    }

    // MARK: - Scroll area

    private var scroller: some View {
        ScrollView {
            LazyVStack(spacing: DesignTokens.Spacing.sm, pinnedViews: [.sectionHeaders]) {
                ForEach(sections) { section in
                    Section {
                        monthGrid(section)
                            .id(section.id)
                    } header: {
                        monthHeader(section)
                    }
                }
            }
            .scrollTargetLayout()
        }
        .scrollEdgeEffectStyle(.soft, for: .vertical)
        .scrollIndicators(.never)
        // The offset moves for every kind of scroll (wheel, trackpad, momentum, drag), unlike phase callbacks.
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { old, new in
            guard LensGate.isScrollMovement(from: old, to: new) else { return }
            gate.scrolled(cursor: NSEvent.mouseLocation)
            guard LensGate.scrollHasLensToHide(isHovering: hoveredKey != nil, lensVisible: lensVisible, lensPresent: lensCell != nil) else { return }
            hideLens(immediately: true)
        }
        // Read-only on purpose: a `scrollPosition(id:)` binding is two-way, and SwiftUI re-applied it each time
        // hovering re-rendered the view, snapping the calendar to a month edge while the cursor moved.
        .onScrollTargetVisibilityChange(idType: String.self, threshold: 0.01) { visible in
            // A trackpad tick each time a new month slides under the pinned header, a click for a new year.
            guard let new = HistoryLayout.topmostMonthID(visible: visible, in: sections) else { return }
            let old = topMonth.id
            topMonth.id = new
            guard let old, old != new else { return }
            HapticPlayer.shared.play(HistoryHaptics.cueForMonthChange(from: old, to: new), timing: .immediate)
        }
    }

    private var weekdayHeader: some View {
        HStack(spacing: DesignTokens.History.cellSpacing) {
            ForEach(Self.weekdayLabels, id: \.self) { label in
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func monthHeader(_ section: MonthSection) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline) {
                Text(section.title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(TimeFormatting.format(seconds: section.totalSeconds))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            Text(monthSubtitle(section))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, DesignTokens.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        // A material chip, not glass: glass is drawn outside its scroll view's clip and spills past the card edge.
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.monthHeader, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.monthHeader, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 0.5)
        }
    }

    private func monthSubtitle(_ section: MonthSection) -> String {
        guard section.activeDays > 0 else { return "No time tracked" }
        let days = section.activeDays == 1 ? "1 active day" : "\(section.activeDays) active days"
        return "\(days) · avg \(TimeFormatting.format(seconds: section.averageSeconds)) a day"
    }

    private func monthGrid(_ section: MonthSection) -> some View {
        VStack(spacing: DesignTokens.History.cellSpacing) {
            ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: DesignTokens.History.cellSpacing) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                        if let cell {
                            dayCell(cell)
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(height: DesignTokens.History.cellHeight)
                        }
                    }
                }
            }
        }
    }

    private func dayCell(_ cell: DayCell) -> some View {
        let tone = DesignTokens.heatmapTextTone(forSeconds: cell.seconds, accent: accent, accentEnd: accentEnd, fades: accentFades)
        let isHovered = hoveredKey == cell.key
        return VStack(alignment: .leading, spacing: 0) {
            if cell.isToday {
                Text("\(cell.dayNumber)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(colorScheme == .dark ? Color.white : Color.black))
                    .padding(.leading, -3)
            } else {
                Text("\(cell.dayNumber)")
                    .font(.system(size: 10, weight: .semibold))
                    .opacity(tone == .adaptive ? 0.7 : 0.9)
            }
            Spacer(minLength: 0)
            Text(TimeFormatting.compact(seconds: cell.seconds))
                .font(.system(size: 9, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(textColor(for: tone))
        .padding(4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: DesignTokens.History.cellHeight)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.dayCell)
                .fill(DesignTokens.heatmapColor(forSeconds: cell.seconds, accent: accent, accentEnd: accentEnd, fades: accentFades))
                // Scoped to the fill: an animation wrapped around the whole calendar made it jump to the top.
                .animation(DesignTokens.Motion.recolor, value: accent)
                .animation(DesignTokens.Motion.recolor, value: accentEnd)
        )
        .overlay {
            if cell.isToday && !reduceMotion {
                TodayShimmer(cornerRadius: DesignTokens.Radius.dayCell)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.dayCell)
                .strokeBorder(
                    Color.primary.opacity(isHovered || cell.isToday ? 0.9 : 0),
                    lineWidth: cell.isToday ? 2 : 1.5
                )
        }
        .overlay {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.dayCell)
                .fill(Color.white.opacity(isHovered ? 0.10 : 0))
        }
        .opacity(cell.isFuture ? 0.35 : 1)
        .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.dayCell))
        // The day under the cursor lifts; the 4pt gaps leave room for the extra size without crowding neighbours.
        .scaleEffect(isHovered && !reduceMotion ? 1.04 : 1)
        .shadow(color: .black.opacity(isHovered ? 0.18 : 0), radius: isHovered ? 4 : 0, y: isHovered ? 2 : 0)
        .zIndex(isHovered ? 1 : 0)
        .animation(reduceMotion ? nil : DesignTokens.Motion.lens, value: isHovered)
        .background {
            // Reads this cell's position in the viewport only at the moment it becomes hovered.
            GeometryReader { proxy in
                Color.clear.onChange(of: hoveredKey) { _, new in
                    if new == cell.key {
                        requestLens(for: cell, frame: proxy.frame(in: .named(Self.viewportSpace)))
                    }
                }
            }
        }
        .onHover { isHovering in
            guard !cell.isFuture else { return }
            if isHovering {
                hoveredKey = cell.key
                hoverHaptic(for: cell)
            } else if hoveredKey == cell.key {
                dwellTask?.cancel()
                hoveredKey = nil
                hideLens(immediately: false)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: cell))
    }

    /// Scrolling slides cells under a still cursor and fires hover on each; like the lens, the feel waits
    /// until the cursor itself moves again.
    private func hoverHaptic(for cell: DayCell) {
        guard gate.allowsLens else { return }
        guard let cue = HistoryHaptics.cue(for: cell, in: monthSection(for: cell)) else { return }
        HapticPlayer.shared.play(cue, timing: .immediate)
    }

    private func textColor(for tone: DesignTokens.HeatmapTextTone) -> Color {
        switch tone {
        case .light: .white
        case .dark: .black
        case .adaptive: .primary
        }
    }

    private func accessibilityLabel(for cell: DayCell) -> String {
        let date = Self.fullDateFormatter.string(from: cell.date)
        return cell.seconds > 0 ? "\(date), \(TimeFormatting.format(seconds: cell.seconds))" : "\(date), no time tracked"
    }

    // MARK: - Glass lens

    private func monthSection(for cell: DayCell) -> MonthSection? {
        sections.first { $0.id == String(cell.key.prefix(7)) }
    }

    /// Entry point for a freshly hovered day. A lens that is already up glides to the new day at once;
    /// the first one waits for the cursor to rest so it never flashes over a cursor that is passing through.
    private func requestLens(for cell: DayCell, frame: CGRect) {
        pendingLens = (cell, frame)
        guard gate.allowsLens else { return }
        if lensVisible {
            showLens(for: cell, frame: frame)
            return
        }
        dwellTask?.cancel()
        dwellTask = Task {
            try? await Task.sleep(for: DesignTokens.Motion.lensDwell)
            guard !Task.isCancelled, gate.allowsLens, hoveredKey == cell.key else { return }
            // A hover-exit can go missing; never show a lens for a day the cursor has already left.
            guard !LensGate.shouldDismiss(lensVisible: true, pointer: pointer.location, hoveredFrame: frame) else { return }
            showLens(for: cell, frame: frame)
        }
    }

    /// Backstop for a lost hover-exit: a beat after the cursor stops moving, a lens that is not over the
    /// hovered day is dismissed. The delay lets a glide to a neighbouring day update the frame first.
    private func scheduleDismissCheck() {
        guard lensVisible else { return }
        dismissTask?.cancel()
        dismissTask = Task {
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            if LensGate.shouldDismiss(lensVisible: lensVisible, pointer: pointer.location, hoveredFrame: lensFrame) {
                hideLens(immediately: true)
            }
        }
    }

    /// Lifts the post-scroll suppression once the cursor has travelled a few points, then lets the
    /// day under it start its dwell.
    private func cursorMoved() {
        guard gate.cursorMoved(to: NSEvent.mouseLocation) else { return }
        if let pending = pendingLens, hoveredKey == pending.cell.key {
            requestLens(for: pending.cell, frame: pending.frame)
        }
    }

    private func showLens(for cell: DayCell, frame: CGRect) {
        hideTask?.cancel()
        removeTask?.cancel()
        if lensVisible {
            // Already showing: glide to the new day.
            withAnimation(reduceMotion ? nil : DesignTokens.Motion.lens) {
                lensCell = cell
                lensFrame = frame
            }
        } else {
            // First appearance: place it instantly, then fade in, so it never flies in from a stale spot.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                lensCell = cell
                lensFrame = frame
            }
            withAnimation(DesignTokens.Motion.lensFade) { lensVisible = true }
            HapticPlayer.shared.play(.tick, timing: .immediate)
        }
    }

    private func hideLens(immediately: Bool) {
        hideTask?.cancel()
        dwellTask?.cancel()
        dismissTask?.cancel()
        hoveredKey = immediately ? nil : hoveredKey
        let hide = {
            guard hoveredKey == nil else { return }
            withAnimation(DesignTokens.Motion.lensFade) { lensVisible = false }
            removeLensWhenFaded()
        }
        if immediately {
            hide()
        } else {
            // Moving between neighbouring days exits one and enters the next; wait a beat before hiding.
            hideTask = Task {
                try? await Task.sleep(for: .milliseconds(70))
                guard !Task.isCancelled else { return }
                hide()
            }
        }
    }

    /// Glass keeps drawing after its parent fades to zero opacity, so a hidden lens would stay on screen.
    /// Once the fade is done the lens leaves the view tree.
    private func removeLensWhenFaded() {
        removeTask?.cancel()
        removeTask = Task {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, !lensVisible else { return }
            lensCell = nil
        }
    }
}

private final class TopMonthBox {
    var id: String?
}

/// Observable so the hover bubble can follow the cursor. Nothing in the calendar's own body reads it, so only
/// the bubble re-renders as the cursor moves.
@Observable
private final class PointerBox {
    var location: CGPoint = .zero
}

/// The hover bubble: one short line, a small chip comparing the day with its month, and a tail pointing at
/// the cursor. It grows out of the cursor and trails it with a soft spring.
private struct HoverLens: View {
    let cell: DayCell
    let month: MonthSection?
    let visible: Bool
    let pointer: PointerBox
    let viewportWidth: CGFloat
    let reduceMotion: Bool

    @State private var size = CGSize(width: 150, height: 30)

    private static let tailHeight: CGFloat = 7

    var body: some View {
        let place = LensPlacement.make(pointer: pointer.location, size: size, viewportWidth: viewportWidth)
        let text = DayLensText.make(for: cell, in: month)
        let glide: Animation? = visible && !reduceMotion ? DesignTokens.Motion.lensTrail : nil
        return HStack(spacing: 6) {
            Text(text.label)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
            if let delta = text.delta {
                Text(delta)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.white.opacity(0.16)))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .padding(place.above ? .bottom : .top, Self.tailHeight)
        .fixedSize()
        // A light dark tint keeps the days underneath from bleeding through the text.
        .glassEffect(.regular.tint(.black.opacity(0.3)), in: BubbleShape(tailFraction: place.tailFraction, tailHeight: Self.tailHeight, tailUp: !place.above))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        // Grows out of the tail tip, which is where the cursor is.
        .scaleEffect(visible || reduceMotion ? 1 : 0.96, anchor: UnitPoint(x: place.tailFraction, y: place.above ? 1 : 0))
        .opacity(visible ? 1 : 0)
        .offset(x: place.origin.x, y: place.origin.y)
        .animation(glide, value: place)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A capsule with a small curved tail on its top or bottom edge, pointing at `tailFraction` of its width.
private struct BubbleShape: Shape {
    var tailFraction: CGFloat
    let tailHeight: CGFloat
    let tailUp: Bool

    var animatableData: CGFloat {
        get { tailFraction }
        set { tailFraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var body = rect
        if tailUp { body.origin.y += tailHeight }
        body.size.height -= tailHeight
        var path = Path(roundedRect: body, cornerRadius: body.height / 2, style: .continuous)

        let half: CGFloat = 7
        let inset = body.height / 2 + half
        let x = min(max(rect.minX + tailFraction * rect.width, rect.minX + inset), rect.maxX - inset)
        let edge = tailUp ? body.minY : body.maxY
        let tip = tailUp ? rect.minY : rect.maxY
        let toward: CGFloat = tailUp ? 1 : -1
        var tail = Path()
        tail.move(to: CGPoint(x: x - half, y: edge + toward * 0.5))
        tail.addQuadCurve(to: CGPoint(x: x, y: tip), control: CGPoint(x: x - 2, y: tip + toward))
        tail.addQuadCurve(to: CGPoint(x: x + half, y: edge + toward * 0.5), control: CGPoint(x: x + 2, y: tip + toward))
        tail.closeSubpath()
        path.addPath(tail)
        return path
    }
}

/// A faint sheen drifting across today's cell. Isolated in its own view so only it re-renders per frame.
private struct TodayShimmer: View {
    let cornerRadius: CGFloat
    @Environment(\.panelVisible) private var panelVisible

    private static let period: TimeInterval = 3.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !panelVisible)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: Self.period) / Self.period
            GeometryReader { geo in
                let band = geo.size.width * 0.9
                LinearGradient(
                    colors: [.clear, .white.opacity(0.3), .clear],
                    startPoint: .leading, endPoint: .trailing
                )
                .frame(width: band)
                .offset(x: -band + (geo.size.width + band) * phase)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .allowsHitTesting(false)
        }
    }
}
