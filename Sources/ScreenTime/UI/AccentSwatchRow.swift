import SwiftUI

/// Inline accent picker. The system ColorPicker opens a separate window, which dismisses
/// a `.window`-style MenuBarExtra panel, so presets are drawn in place instead.
///
/// Solid by default: one color, with the heatmap fading from pale to saturated as hours build.
/// "Fused" adds a From/To pair: tap two swatches (or one curated fusion) and the heatmap blends
/// between them. `endHex == ""` means solid. "Intensity fade" (fused only) chooses whether the
/// blended cells still fade with hours or show full-strength hue.
struct AccentSwatchRow: View {
    @Binding var startHex: String
    @Binding var endHex: String
    @Binding var fadesWithIntensity: Bool

    @State private var isFusing: Bool
    @State private var slot: AccentSlot
    /// How far the fused-controls drawer is open (0...1) and how visible its contents are. Kept apart from
    /// `isFusing` so height and fade each get their own animation.
    @State private var drawerProgress: CGFloat
    @State private var drawerOpacity: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 8)

    init(startHex: Binding<String>, endHex: Binding<String>, fadesWithIntensity: Binding<Bool>) {
        _startHex = startHex
        _endHex = endHex
        _fadesWithIntensity = fadesWithIntensity
        let fused = !endHex.wrappedValue.isEmpty
        _isFusing = State(initialValue: fused)
        _slot = State(initialValue: .from)
        _drawerProgress = State(initialValue: fused ? 1 : 0)
        _drawerOpacity = State(initialValue: fused ? 1 : 0)
    }

    private var pair: AccentPair {
        AccentPair(start: startHex, end: endHex.isEmpty ? nil : endHex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                Text("Accent Color")
                Spacer()
                modePicker
            }

            // The drawer spacing lives inside `fusedControls`, so a closed drawer leaves no stray gap.
            VStack(alignment: .leading, spacing: 0) {
                fusionPresetRow
                DrawerLayout(progress: drawerProgress) {
                    fusedControls
                        .opacity(drawerOpacity)
                        .scaleEffect(Self.contentScale(forOpacity: drawerOpacity, reduceMotion: reduceMotion), anchor: .top)
                        .allowsHitTesting(isFusing)
                        .accessibilityHidden(!isFusing)
                }
                .clipped()
            }

            LazyVGrid(columns: Self.columns, spacing: 0) {
                ForEach(DesignTokens.accentPresets, id: \.self) { hex in
                    swatch(hex)
                }
            }
        }
    }

    /// The fused controls grow from 96% as they fade in, hinged on their top edge, so they seem to come out of
    /// the preset row above. It rides the same fade as the opacity, so the two always agree. This is the
    /// entrance the controls had before the drawer, kept now inside the drawer's clip.
    static func contentScale(forOpacity opacity: Double, reduceMotion: Bool) -> CGFloat {
        reduceMotion ? 1 : 0.96 + 0.04 * CGFloat(opacity)
    }

    private var fusedControls: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            slotRow
            Toggle("Intensity fade", isOn: $fadesWithIntensity)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.caption)
                .onChange(of: fadesWithIntensity) { _, on in
                    HapticPlayer.shared.play(on ? .click : .tick)
                }
        }
        .padding(.top, DesignTokens.Spacing.sm)
    }

    /// One spring opens or closes the drawer, so everything below it moves with it. Closing is quicker
    /// than opening. Reduce Motion drops the height motion and keeps a short cross-fade.
    private func setDrawer(open: Bool) {
        isFusing = open
        withAnimation(reduceMotion ? nil : (open ? DesignTokens.Motion.expand : DesignTokens.Motion.collapse)) {
            drawerProgress = open ? 1 : 0
        }
        withAnimation(reduceMotion ? DesignTokens.Motion.reduced : (open ? DesignTokens.Motion.drawerFadeIn : DesignTokens.Motion.drawerFadeOut)) {
            drawerOpacity = open ? 1 : 0
        }
    }

    private func hoverTick(_ hovering: Bool) {
        if hovering { HapticPlayer.shared.play(.tick, timing: .immediate) }
    }

    // MARK: - Fuse controls

    private enum Mode: String, CaseIterable, Identifiable {
        case solid = "Solid"
        case fused = "Fused"
        var id: String { rawValue }
    }

    private var modePicker: some View {
        Picker("Accent mode", selection: Binding(
            get: { isFusing ? Mode.fused : Mode.solid },
            set: { setFusing($0 == .fused) }
        )) {
            ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .controlSize(.small)
    }

    private func setFusing(_ fusing: Bool) {
        guard fusing != isFusing else { return }
        HapticPlayer.shared.play(.click)
        setDrawer(open: fusing)
        if fusing {
            slot = .to
        } else {
            endHex = ""
            slot = .from
        }
    }

    private var fusionPresetRow: some View {
        HStack(spacing: 4) {
            ForEach(DesignTokens.fusionPresets) { preset in
                let isCurrent = AccentSelection.same(preset.start, startHex)
                    && endHex.isEmpty == false
                    && AccentSelection.same(preset.end, endHex)
                Button {
                    HapticPlayer.shared.play(.thud)
                    startHex = preset.start
                    endHex = preset.end
                    if !isFusing { setDrawer(open: true) }
                    slot = .from
                } label: {
                    Capsule()
                        .fill(DesignTokens.gradient(from: Color(hex: preset.start), to: Color(hex: preset.end)))
                        .overlay { Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 0.5) }
                        .frame(height: 16)
                        .overlay {
                            Capsule()
                                .strokeBorder(Color.primary.opacity(isCurrent ? 0.9 : 0), lineWidth: 1.5)
                                .padding(-3)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleSwatchStyle())
                .onHover(perform: hoverTick)
                .accessibilityLabel("\(preset.name) fusion")
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
        }
        .animation(DesignTokens.Motion.expand, value: startHex)
        .animation(DesignTokens.Motion.expand, value: endHex)
    }

    /// From / To chips around a live preview of the blend. The highlighted chip receives the next tap.
    private var slotRow: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            slotChip(.from, title: "From", hex: startHex)
            Capsule()
                .fill(DesignTokens.gradient(
                    from: Color(hex: startHex),
                    to: endHex.isEmpty ? nil : Color(hex: endHex)
                ))
                .overlay { Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 0.5) }
                .frame(height: 8)
                .frame(maxWidth: .infinity)
            slotChip(.to, title: "To", hex: endHex.isEmpty ? nil : endHex)
        }
    }

    private func slotChip(_ target: AccentSlot, title: String, hex: String?) -> some View {
        let isActive = slot == target
        return Button {
            HapticPlayer.shared.play(.thud)
            slot = target
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(hex.map { Color(hex: $0) } ?? Color.primary.opacity(0.12))
                    .overlay { Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5) }
                    .frame(width: 12, height: 12)
                Text(title)
                    .font(.caption2.weight(.medium))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.primary.opacity(isActive ? 0.16 : 0)))
            .overlay { Capsule().strokeBorder(Color.primary.opacity(isActive ? 0 : 0.12), lineWidth: 0.5) }
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleSwatchStyle())
        .onHover(perform: hoverTick)
        .animation(DesignTokens.Motion.lensFade, value: isActive)
        .accessibilityLabel("\(title) color")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    // MARK: - Swatches

    private func select(_ hex: String) {
        HapticPlayer.shared.play(.thud)
        let result = AccentSelection.tap(hex, slot: slot, fusing: isFusing, current: pair)
        startHex = result.pair.start
        endHex = result.pair.end ?? ""
        slot = result.nextSlot
    }

    /// Solid color with a glassy highlight. Real tinted glass washes out inside the nested glass cards.
    private func swatch(_ hex: String) -> some View {
        let isSelected = AccentSelection.isSelected(hex, in: pair)
        let isEnd = !endHex.isEmpty && AccentSelection.same(hex, endHex)
        return Button {
            select(hex)
        } label: {
            Circle()
                .fill(Color(hex: hex))
                .overlay {
                    Circle().fill(LinearGradient(
                        colors: [.white.opacity(0.45), .white.opacity(0.0)],
                        startPoint: .top, endPoint: .center
                    ))
                }
                .overlay { Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5) }
                .frame(width: 17, height: 17)
                .overlay {
                    // Dashed ring marks the "To" end of a fusion; the "From" end keeps the solid ring.
                    Circle()
                        .strokeBorder(
                            Color.primary.opacity(isSelected ? 0.9 : 0),
                            style: StrokeStyle(lineWidth: 1.5, dash: isEnd ? [3, 2] : [])
                        )
                        .padding(-3.5)
                }
                .scaleEffect(isSelected ? 1.06 : 1)
                .frame(maxWidth: .infinity)
                .frame(height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleSwatchStyle())
        .onHover(perform: hoverTick)
        .animation(DesignTokens.Motion.expand, value: isSelected)
        .accessibilityLabel("Accent color #\(hex)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Reveals its single child by height, like a drawer. The child is always laid out at full size and
/// clipped, so nothing inside reflows while it opens. `progress` is animatable, so every neighbour
/// follows the same spring frame by frame instead of jumping to its final place.
struct DrawerLayout: Layout {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: size.width, height: size.height * max(progress, 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let size = child.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        child.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: size.height))
    }
}

private struct PressScaleSwatchStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(DesignTokens.Motion.lensFade, value: configuration.isPressed)
    }
}
