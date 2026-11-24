# T061 — Dock the mini player above the tab bar and let it be dismissed

| | |
|---|---|
| Phase | P9 — Library and player chrome |
| Depends on | 036, 060 |
| Unblocks | — |
| Status | `done` |

**Objective.** The mini player sits above the tab bar on iOS 26/27 with no overlap, occupies the bottom slot freed by task 060, and can be dismissed without interrupting narration.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Playback controls* · *Product screen blueprints › Now Playing* · *Foundations and tokens › Elevation: glow, not gray shadow*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Modify: `BookReader/App/RootTabView.swift` (`safeAreaInset` placement)
- Create: `BookReader/Features/Player/MiniPlayerBar.swift`
- Modify: `BookReader/Speech/NowPlayingController.swift` (dismissed state — never a stop)
- Modify: `design/index.html` (docked bar + dismiss affordance)
- Modify: `docs/03-design-spec.md` (player chrome)

## Steps

1. Root cause: `.safeAreaInset(edge: .bottom)` is applied to the `TabView` itself. On iOS 26+ the tab bar floats over content and participates in each tab's safe area, not the container's, so the inset is laid out exactly where the bar is drawn and covers the labels.
2. Move `MiniPlayerBar` into each tab's own `safeAreaInset(edge: .bottom)` — one view reading the shared `NowPlayingController`; playback lives in the controller, so re-parenting the view across tabs cannot restart audio. Alternatively keep a single host and offset it by the measured tab-bar height. Verify on hardware, not in the simulator.
3. Add a dismiss control (`xmark`) at the trailing edge: it hides the bar and keeps the session playing. The bar returns on a new session, when the Listening tab is opened, or from the Now Playing entry point — never silently mid-scroll.
4. The bar keeps its spec: cover 34×51, title, secondary line (chapter or "Translating…"), 44 pt play/pause hit area, tap opens Now Playing, glow only while playing.
5. Document the docked bar and the dismiss affordance in `design/index.html` and `docs/03-design-spec.md` — neither exists there yet.

## Verification

- [x] On the iPhone 14 (iOS 27.2.1) the bar never covers a tab label, on all three tabs, with and without a session
  Physical frame probe: bar `(0, 686, 390, 75)`, tab bar `(0, 761, 390, 83)`, `overlaps=false` ([`061-device-probe.log`](../docs/evidence/061-device-probe.log)). XCUITest on iPhone 17 / iOS 26.5 measured `overlap=false` on Library, Listening and Settings ([`061-library-docked.png`](../docs/evidence/061-library-docked.png), [`061-listening.png`](../docs/evidence/061-listening.png), [`061-settings.png`](../docs/evidence/061-settings.png)). No session renders no bar.
- [x] Dismissing the bar leaves narration running: audio continues, lock-screen controls still work, and the session is intact in the Listening tab
  The `xmark` only sets `isMiniPlayerDismissed`; no pause/stop/teardown. XCUITest: dismissal survived a tab switch, Listening restored the bar with the session intact. `dismissingMiniPlayerKeepsNarrationRunning` asserts `.playing` after dismissal and that remote Next/Pause still drive the cursor. Hardware lock-screen title remained `Seed Book 58` while hidden ([`061-mini-player.txt`](../docs/evidence/061-mini-player.txt)).
- [x] Force-quit and relaunch restores the bar for the active session
  XCUITest terminated and relaunched: `[T061UI] relaunch restored the bar` ([`061-relaunch.png`](../docs/evidence/061-relaunch.png)). Dismissal is in-memory view state and is reset by a new session.
- [x] The Reader's own transport row is unchanged and does not double up with the docked bar
  `[T061UI] reader opened without the docked mini player`; [`061-reader.png`](../docs/evidence/061-reader.png) shows only the Reader's chapter transport.
- [x] `Scripts/design-lint.sh` passes and both design documents describe the docked bar
  `design-lint: clean`. `design/index.html` has the *Components and states › Mini player* specimen; `docs/03-design-spec.md` §4 and §5.1/§5.3 describe the docked bar and dismiss affordance.

Full suite on the branch tip: `Test run with 246 tests in 42 suites passed after 103.367 seconds.`

## Notes

Dismissal is view state, not a stop — the whole point is uninterrupted listening. Keep the flag on `NowPlayingController` so it survives tab switches, and reset it when a new book starts.
