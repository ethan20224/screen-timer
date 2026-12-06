# Copy-prompt button, Antigravity header, refresh spin: design

Approved by Ethan in conversation on 2026-12-07 (options viewed as live mockups, picks: button E, glow colour b, glow 3).

## Intent
Ethan pastes the same "no AI slop" operating prompt into AI coding sessions all day. He wants one tap in the menu-bar panel that copies it, with a satisfying but quiet confirmation. Two unrelated polish items ride along: the Gemini card header becomes Antigravity, and the card's refresh button stops spinning for the full fetch time.

## Goals
1. A round copy button in the panel's top-right (the empty space right of the timer) that copies the prompt to the clipboard.
2. Confirmation: icon swaps copy -> tick, a thin ring pulses once, a `thud` haptic fires, and a glow plays once around the panel edge. Everything returns to rest after about 1.7 s.
3. Gemini card header shows the word "Antigravity" and the Antigravity logo as a frosted glass tile lit from behind (M1 + M2 mix).
4. The card's refresh button turns for a fixed short time (one full turn, 0.8 s) instead of looping until the fetch ends.

## Non-goals / anti-goals
- No editable prompt, no multiple prompts, no settings toggle for this (YAGNI; one fixed prompt).
- No new windows that take focus, no popups. The panel must never close because of the copy action.
- Refresh item changes only the spin time. The rainbow edge light and the "Updating" word stay exactly as they are (Ethan confirmed).
- No type or file renames (`GeminiUsageCardView`, `GeminiDesignTokens` keep their names).
- No commits unless Ethan asks.

## Decisions
- **Button E "tinted glass"**: 26 pt disc (shrunk from the 30 pt mock: at the compact 260 pt panel width a 30 pt disc does not fit beside "23h 59m :59"; measured text widths 118.3 pt + 23.8 pt), accent-tinted glass, accent-lit icon. Press scale 0.92, hover fill, tooltip "Copy prompt". Drawn fills, not nested `.glassEffect` (it washes out inside the panel, per the note in `AccentSwatchRow.swift`).
- **Glow 3 "corner ripple", colour b**: accent (or fused pair) as soft outer ring, thin brighter core (accent mixed 60% toward white). Starts at the button, travels round the panel edge, about 1.2 s, plays once. Drawn in a separate transparent, click-through, non-key child window 40 pt larger than the panel on every side, so it glows outside the panel.
- **Reduce Motion**: ripple replaced by a plain whole-ring fade (about 0.9 s); icon swap becomes a cross-fade.
- **Haptic**: existing `HapticCue.thud` ("you committed").
- **Prompt text**: Ethan's words with spelling fixed, capital letters and full stops added, and one word changed ("the architecture of the," -> "the architecture of it"). Text is pinned in `PromptText.operatingRules`.
- **Logo**: real Antigravity gradient mark taken from `/Applications/Antigravity IDE.app/.../out/media/antigravity-gradient-logo.svg`, rasterised to PNG (SVG filters are not renderable in SwiftUI) and embedded as base64 in a Swift file, because `scripts/build-app.sh` ships no resource bundle. Tile: frosted white fill 0.24 -> 0.07, 0.6 pt rim, top highlight, warm shadow above and blue shadow below at 60% strength, blurred copy of the mark behind.
- **Refresh spin**: `GeminiDesignTokens.Motion.refreshSpin` = one 360 degree turn, 0.8 s, ease-in-out; the real fetch continues unchanged and the button stays disabled while it runs. Ethan's "Claude bar" button could not be found on this Mac to measure, so 0.8 s is a tunable constant.

## Approaches considered
1. Glow as a separate child window (chosen): the only way to draw outside the panel; needs a runtime check that the panel does not dismiss.
2. Glow inside the panel edge only: simplest, but not what Ethan chose.
3. Ethan's pick E over A/B/C/D, glow 3 over 1/2/4/5.

## Left to the builder
Exact easing numbers inside the 1.2 s ripple, the ring blur radius (9 pt in the mock), and the tick-draw timing, all matched to the mock in `copy-button-options.html`.
