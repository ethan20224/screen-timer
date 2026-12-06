# Copy-prompt button, Antigravity header, refresh spin: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a copy-prompt button with a corner-ripple glow to the menu-bar panel, swap the Gemini card header to Antigravity, and make the card's refresh button turn once for 0.8 s.

**Architecture:** Pure logic (clipboard writer, feedback state machine, glow geometry/timing) lives in `Core/` and `UI/*Geometry` with XCTest coverage. SwiftUI views (button, glow ring, logo tile) are drawn with plain fills, matching the panel's existing style. The glow is a separate transparent click-through child `NSPanel` around the MenuBarExtra window.

**Tech Stack:** Swift 6.2 / SwiftUI / AppKit, macOS 26, XCTest, SwiftPM executable target (no resource bundle).

**Spec:** `docs/superpowers/specs/2026-12-07-copy-prompt-button-design.md`

## Global Constraints
- Baseline before this work: 143 tests pass (`swift test`).
- Button is 26 pt, trailing padding -4, `Spacer(minLength: 4)` before it; compact panel inner width is 212 pt after paddings.
- Glow window margin 40 pt on every side; ripple duration 1.2 s; rest delay 1.7 s; one `HapticCue.thud` per copy.
- Ring colours: soft ring = accent (to `accentEnd` if fused), core line = accent mixed 60% toward white.
- Refresh spin: one 360 degree turn, 0.8 s, `Animation.timingCurve(0.65, 0, 0.35, 1, duration: 0.8)`.
- No type/file renames. No commits (the user has not asked). Do not touch the rim ribbon or "Updating" label.
- Prompt text exactly as pinned in Task 1.

## Review Focus
- "23h 59m :59" beside the button at the compact 260 pt panel width must not overflow (Task 3 test).
- Copy tapped twice within 1.7 s: the first timer must not clear the second tick (Task 2 test).
- Panel closes mid-ripple: the glow child window must be removed at once (Task 4 test).
- Reduce Motion on: glow is a plain fade, never the travelling band (Task 4 test).
- Clipboard already holds other content: copy replaces it, never appends (Task 1 test).
- Panel expanded (380 pt) vs compact (260 pt): glow frame follows the live window frame (Task 4 test).

---

### Task 1: Prompt text and clipboard writer
**Files:** Create `Sources/ScreenTime/Core/PromptClipboard.swift`; Test `Tests/ScreenTimeTests/PromptClipboardTests.swift`
**Interfaces:** Produces `enum PromptText { static let operatingRules: String }`; `struct PromptCopier { init(pasteboard: NSPasteboard = .general); @discardableResult func copy() -> Bool }`.
- [ ] Write tests: copy puts exactly `PromptText.operatingRules` on a private `NSPasteboard(name:)`; returns true; a pre-existing string is replaced; text starts "I am anti AI slop." and ends "genuinely impress me."; contains none of "whhatever", "dispclined", "udnertand".
- [ ] Run `swift test --filter PromptClipboardTests`; expect compile failure/FAIL.
- [ ] Implement the two types; `copy()` = `clearContents()` then `setString(_, forType: .string)`. Text constant is the spec's approved prompt (spelling fixed, "the architecture of it").
- [ ] Run the filter again; expect PASS.

### Task 2: Copy feedback state
**Files:** Create `Sources/ScreenTime/Core/CopyFeedback.swift`; Test `Tests/ScreenTimeTests/CopyFeedbackTests.swift`
**Interfaces:** Produces `@MainActor final class CopyFeedback: ObservableObject { @Published private(set) var isCopied: Bool; @Published private(set) var pulse: Int; static let restDelay: Duration; init(schedule:); func didCopy() }`, same `schedule` closure type as `HapticPlayer`.
- [ ] Tests with a fake schedule box: `didCopy()` -> `isCopied == true`, `pulse == 1`, one item scheduled with `restDelay == .milliseconds(1700)`; running it -> `isCopied == false`, pulse stays 1; two `didCopy()` calls: running the FIRST scheduled item leaves `isCopied == true`, running the second clears it, `pulse == 2`.
- [ ] Run filter; FAIL. Implement with a generation counter so stale timers are ignored. Run; PASS.

### Task 3: Copy button and hero integration
**Files:** Create `Sources/ScreenTime/UI/CopyPromptButton.swift`; Modify `Sources/ScreenTime/UI/MenuBarContentView.swift` (extract `hero` into `struct HeroRow`, add button, state, action); Test `Tests/ScreenTimeTests/HeroRowFitTests.swift`
**Interfaces:** Produces `struct CopyPromptButton: View { let isCopied: Bool; let accent: Color; let accentEnd: Color?; let action: () -> Void }`; `struct HeroRow: View { let seconds: Int; let typographyStyle: TypographyStyle; let accent: Color; let accentEnd: Color?; let isCopied: Bool; let onCopy: () -> Void }`. Consumes Task 1 `PromptCopier`, Task 2 `CopyFeedback`.
- [ ] Test: `NSHostingView(rootView: HeroRow(seconds: 23*3600+59*60+59, ...)).fittingSize.width <= 228` (compact inner 228 incl. the row's 16 pt horizontal padding), and the same for `seconds: 0`.
- [ ] Run; FAIL (types missing). Implement `CopyPromptButton` per spec: 26 pt disc, tinted glass fill (accent 26% over white 8%), rim, accent-lit icon, copy -> tick swap with 200 ms blur/scale cross-fade, one ring pulse, press scale 0.92, hover fill, `.help("Copy prompt")`, accessibility label "Copy prompt"; Reduce Motion = plain cross-fade.
- [ ] In `MenuBarContentView`: `@StateObject copyFeedback = CopyFeedback()`; action = `PromptCopier().copy()`, `HapticPlayer.shared.play(.thud)`, `copyFeedback.didCopy()`. Replace `hero` with `HeroRow`.
- [ ] Run filter + `swift build`; PASS.

### Task 4: Corner-ripple glow
**Files:** Create `Sources/ScreenTime/UI/CopyGlowGeometry.swift`, `CopyGlowView.swift`, `CopyGlowController.swift`; Modify `MenuBarContentView.swift` (own controller, attach window, capture button centre, play on `copyFeedback.pulse`, cancel in `panelDidHide`); Test `Tests/ScreenTimeTests/CopyGlowTests.swift`
**Interfaces:** Produces `enum CopyGlowGeometry { static let margin: CGFloat = 40; static let duration: TimeInterval = 1.2; static func windowFrame(forPanel: CGRect) -> CGRect; static func rippleOrigin(buttonCenter: CGPoint) -> CGPoint; static func progress(elapsed: TimeInterval) -> Double; static func bandRadius(progress: Double) -> CGFloat; static func rippleOpacity(progress: Double) -> Double; static func fadeOpacity(progress: Double) -> Double }`; `@MainActor final class CopyGlowController { init(schedule:); func attach(to: NSWindow?); func play(buttonCenter: CGPoint, accent: Color, accentEnd: Color?, reduceMotion: Bool); func cancel() }`.
- [ ] Tests: `windowFrame` outsets 40 pt each side for a 260 pt and a 380 pt panel; `rippleOrigin` adds 40 to x and y; `progress` clamps to 0...1 at 0, 1.2, 5; `bandRadius(0) == 0`, `bandRadius(1) == 640`; `rippleOpacity` is 0 at 0 and 1, 1 between 0.08 and 0.6; `fadeOpacity` is 0 at 0 and 1, positive at 0.3. Controller (fake parent `NSWindow`, fake schedule): `play` adds exactly one child `NSPanel` with `ignoresMouseEvents == true`, `canBecomeKey == false`, `isOpaque == false`, frame == `windowFrame(forPanel: parent.frame)`; running the scheduled hide removes it; `cancel()` removes it at once; a second `play` while one is showing leaves exactly one child; `play(reduceMotion: true)` still shows one child.
- [ ] Run; FAIL. Implement geometry (pure). Implement `CopyGlowView` (SwiftUI `TimelineView(.animation)`, ring `strokeBorder` 7 pt blurred 9 pt + 1.5 pt core, masked by a `RadialGradient` band `[r-230 clear, r-110 55%, r-40 100%, r clear]` centred on `rippleOrigin`; Reduce Motion path = whole ring with `fadeOpacity`). Implement controller with a `GlowPanel: NSPanel` subclass (borderless, `.nonactivatingPanel`, key/main refused), child of the panel window, level = parent level.
- [ ] Run filter; PASS. Render stills at progress 0.2/0.4/0.7 with `ImageRenderer` to the scratchpad and look at them.

### Task 5: Antigravity header
**Files:** Create `Sources/ScreenTime/UI/AntigravityLogoData.swift` (base64 PNG, 128 px), `Sources/ScreenTime/UI/AntigravityMark.swift`; Modify `Sources/ScreenTime/UI/GeminiUsageCardView.swift` (header mark and word, user-visible/accessibility strings, remove the now-unused `GeminiSparkleMark`/`GeminiSparkleShape`); Test `Tests/ScreenTimeTests/AntigravityMarkTests.swift`
**Interfaces:** Produces `struct AntigravityMark: View` (20 pt slot, 13 pt logo on a frosted tile, warm shadow above, blue below, blurred copy behind); `enum AntigravityLogo { static var image: NSImage? }`.
- [ ] Test: `AntigravityLogo.image` is non-nil and 128 px wide; `NSHostingView(rootView: AntigravityMark()).fittingSize == (20, 20)`.
- [ ] Rasterise the real `antigravity-gradient-logo.svg` to a 128 px transparent PNG (Chromium canvas via the browse tool), base64 it into `AntigravityLogoData.swift`.
- [ ] Implement the mark with drawn fills (no nested `.glassEffect`). Replace header `GeminiSparkleMark().frame(13)` + `Text("Gemini")` with `AntigravityMark()` (leading -3) + `Text("Antigravity")`; change every "Gemini" in user-visible and accessibility strings in this file to "Antigravity".
- [ ] `grep -n '"[^"]*Gemini' Sources/ScreenTime/UI/GeminiUsageCardView.swift` shows no user-visible string left. Run filter; PASS.

### Task 6: Refresh spin
**Files:** Modify `Sources/ScreenTime/UI/GeminiDesignTokens.swift` (add `Motion.refreshSpin`, `Motion.refreshSpinSeconds = 0.8`), `GeminiUsageCardView.swift` (`GeminiRefreshButton`); Test `Tests/ScreenTimeTests/GeminiMotionTests.swift`
- [ ] Test `GeminiDesignTokens.Motion.refreshSpinSeconds == 0.8`. Run; FAIL.
- [ ] Add the token. In `GeminiRefreshButton`: when `isRefreshing` turns true and Reduce Motion is off, `withAnimation(refreshSpin) { rotation += 360 }` once; delete the looping `startSpinning`, `settleSpin`, `spinTask` and the `onDisappear` cancel. Leave `.disabled(isRefreshing)`, the rim ribbon, "Updating", haptics and `triggerManualRefresh` untouched. Run; PASS.

### Task 7: Verify everything
- [ ] `swift build -c release` clean; `swift test` all green (143 + new).
- [ ] Render stills of the hero row (rest, copied), the Antigravity header and the glow frames; look at them.
- [ ] Launch the built app and confirm the glow child window appears and the panel stays open (window list), if screen/automation permissions allow; otherwise report as not verified.
