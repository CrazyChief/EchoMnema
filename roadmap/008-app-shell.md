# T008 — Build the app shell: tabs, navigation, theme application

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 005, 006, 007 |
| Unblocks | — |
| Status | `done` |

**Objective.** Three tabs (Library / Listening / Settings) with independent navigation stacks, the ember theme applied at the root, and a docked mini-player slot.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *SwiftUI implementation contract › Theme once at the root* · *Product and experience principles › Reading before chrome*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/App/BookReaderApp.swift`
- Create: `BookReader/App/RootTabView.swift`
- Create: `BookReader/Features/Library/LibraryView.swift` (placeholder)
- Create: `BookReader/Features/Player/ListeningView.swift` (placeholder)
- Create: `BookReader/Features/Settings/SettingsView.swift` (placeholder)

## Steps

1. `@main` app injects the `ModelContainer` and applies `.flxTheme(.ember)` once, at the root.
2. `FLXTabView` with three items and an SF Symbol each (books.vertical, headphones, gearshape).
3. Each tab owns a `NavigationStack`; the mini-player is a bottom inset shared by all tabs.

## Verification

- [x] Tabs switch and each keeps its own back stack — on iPhone 15 / iOS 17.5: push "Listening detail", tab to Library (root), tab back to Listening → detail still pushed; same for Settings
- [x] No tab shows a bordered container or a default system separator — tab and navigation bars configured opaque with `shadowColor == canvas`; screenshots show no hairline; content uses `FLXEmpty` + tonal fills only
- [x] Build + launch on simulator, no console warnings about the environment — `** BUILD SUCCEEDED **`; 106-line unified-log capture, 0 matches for SwiftUI/AttributeGraph/SwiftData warnings
- [x] Matches `design/index.html` › SwiftUI implementation contract › Theme once at the root — `WindowGroup { RootTabView().flxTheme(.ember) }` is the single call; `Scripts/design-lint.sh` → `design-lint: clean`

## Notes

Applying `.flxTheme` per screen instead of at the root is the most common way to end up with a half-themed app. One call, at the root.
