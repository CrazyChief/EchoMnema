# T008 — Build the app shell: tabs, navigation, theme application

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 005, 006, 007 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Three tabs (Library / Listening / Settings) with independent navigation stacks, the ember theme applied at the root, and a docked mini-player slot.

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

- [ ] Tabs switch and each keeps its own back stack
- [ ] No tab shows a bordered container or a default system separator
- [ ] Build + launch on simulator, no console warnings about the environment

## Notes

Applying `.flxTheme` per screen instead of at the root is the most common way to end up with a half-themed app. One call, at the root.
