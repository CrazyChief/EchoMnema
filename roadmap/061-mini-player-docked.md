# T061 — Dock the mini player above the tab bar and let it be dismissed

| | |
|---|---|
| Phase | P9 — Library and player chrome |
| Depends on | 036, 060 |
| Unblocks | — |
| Status | `todo` |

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

- [ ] On the iPhone 14 (iOS 27.2.1) the bar never covers a tab label, on all three tabs, with and without a session
- [ ] Dismissing the bar leaves narration running: audio continues, lock-screen controls still work, and the session is intact in the Listening tab
- [ ] Force-quit and relaunch restores the bar for the active session
- [ ] The Reader's own transport row is unchanged and does not double up with the docked bar
- [ ] `Scripts/design-lint.sh` passes and both design documents describe the docked bar

## Notes

Dismissal is view state, not a stop — the whole point is uninterrupted listening. Keep the flag on `NowPlayingController` so it survives tab switches, and reset it when a new book starts.
