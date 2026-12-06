import AppKit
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
    @State private var topSectionID: String?

    // Hover lens. Keyed by day, not by cell: a cell's equality includes seconds, which changes every tick.
    @State private var hoveredKey: String?
    @State private var lensCell: DayCell?
    @State private var lensFrame: CGRect = .zero
    @State private var lensSize = CGSize(width: 150, height: 36)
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

    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE d MMM")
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
                    lens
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
        .scrollPosition(id: $topSectionID)
        .scrollEdgeEffectStyle(.soft, for: .vertical)
        .scrollIndicators(.never)
        // The offset moves for every kind of scroll (wheel, trackpad, momentum, drag), unlike phase callbacks.
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { old, new in
            guard LensGate.isScrollMovement(from: old, to: new) else { return }
            gate.scrolled(cursor: NSEvent.mouseLocation)
            hideLens(immediately: true)
        }
        .onChange(of: topSectionID) { old, new in
            // A trackpad tick each time a new month slides under the pinned header, a click for a new year.
            guard let old, let new, old != new else { return }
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
        .opacity(cell.isFuture ? 0.35 : 1)
        .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.dayCell))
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
        let month = sections.first { $0.id == String(cell.key.prefix(7)) }
        guard let cue = HistoryHaptics.cue(for: cell, in: month) else { return }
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

    /// A small glass bubble that follows the hovered day and shows its details.
    private var lens: some View {
        let placement = lensPlacement
        return Group {
            if let cell = lensCell {
                VStack(alignment: .leading, spacing: 1) {
                    Text((cell.isToday ? "Today · " : "") + Self.shortDateFormatter.string(from: cell.date))
                        .font(.caption.weight(.semibold))
                    Text(detailLine(for: cell))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .fixedSize()
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.lens, style: .continuous))
                .onGeometryChange(for: CGSize.self) { $0.size } action: { lensSize = $0 }
                // Scales from the edge nearest the cell it points at.
                .scaleEffect(lensVisible || reduceMotion ? 1 : 0.94, anchor: placement.above ? .bottom : .top)
                .opacity(lensVisible ? 1 : 0)
                .offset(x: placement.origin.x, y: placement.origin.y)
                .allowsHitTesting(false)
            }
        }
    }

    private var lensPlacement: (origin: CGPoint, above: Bool) {
        let gap: CGFloat = 6
        let above = lensFrame.minY - lensSize.height - gap >= 0
        let y = above ? lensFrame.minY - lensSize.height - gap : lensFrame.maxY + gap
        let ideal = lensFrame.midX - lensSize.width / 2
        let x = min(max(ideal, 0), max(viewportWidth - lensSize.width, 0))
        return (CGPoint(x: x, y: y), above)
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

    private func detailLine(for cell: DayCell) -> String {
        guard cell.seconds > 0 else { return "No time tracked" }
        var line = TimeFormatting.format(seconds: cell.seconds)
        let monthID = String(cell.key.prefix(7))
        if let month = sections.first(where: { $0.id == monthID }), month.activeDays >= 2, month.averageSeconds > 0 {
            let change = Int((Double(cell.seconds - month.averageSeconds) / Double(month.averageSeconds) * 100).rounded())
            let sign = change > 0 ? "+" : (change < 0 ? "−" : "")
            line += " · \(sign)\(abs(change))% vs \(monthName(month)) avg"
        }
        return line
    }

    private func monthName(_ month: MonthSection) -> String {
        month.title.split(separator: " ").first.map(String.init) ?? month.title
    }
}

private final class PointerBox {
    var location: CGPoint = .zero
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
