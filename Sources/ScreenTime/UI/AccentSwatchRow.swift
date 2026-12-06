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

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 8)

    init(startHex: Binding<String>, endHex: Binding<String>, fadesWithIntensity: Binding<Bool>) {
        _startHex = startHex
        _endHex = endHex
        _fadesWithIntensity = fadesWithIntensity
        let fused = !endHex.wrappedValue.isEmpty
        _isFusing = State(initialValue: fused)
        _slot = State(initialValue: .from)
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

            fusionPresetRow

            if isFusing {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    slotRow
                    Toggle("Intensity fade", isOn: $fadesWithIntensity)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .font(.caption)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }

            LazyVGrid(columns: Self.columns, spacing: 0) {
                ForEach(DesignTokens.accentPresets, id: \.self) { hex in
                    swatch(hex)
                }
            }
        }
        .animation(DesignTokens.Motion.expand, value: isFusing)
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
        if fusing {
            isFusing = true
            slot = .to
        } else {
            isFusing = false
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
                    startHex = preset.start
                    endHex = preset.end
                    isFusing = true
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
        .animation(DesignTokens.Motion.lensFade, value: isActive)
        .accessibilityLabel("\(title) color")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    // MARK: - Swatches

    private func select(_ hex: String) {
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
        .animation(DesignTokens.Motion.expand, value: isSelected)
        .accessibilityLabel("Accent color #\(hex)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct PressScaleSwatchStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(DesignTokens.Motion.lensFade, value: configuration.isPressed)
    }
}
