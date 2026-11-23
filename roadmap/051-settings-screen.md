# T051 — Build the settings screen

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 032, 037, 044 |
| Unblocks | 052, 055 |
| Status | `todo` |

**Objective.** Global defaults and per-book overrides are reachable and honest about storage.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Settings and storage* · *Components and states › Lists and chapter rows*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Settings/SettingsView.swift`
- Create: `BookReader/Features/Settings/SettingsSections.swift`

## Steps

1. Sections (`FLXCard` groups): Reading (size, line height, font), Narration (engine, voice, rate, prefetch), Translation (engine, target, prompt default), Models & storage, About.
2. Each row uses `FLXItem`; value display on the right; no borders, no chevrons drawn as borders.
3. Storage section: audio / translations / models sizes with purge actions and a confirmation.
4. Explicit statement of the 7-day signature reality in About, with the SideStore note.

## Verification

- [ ] Every setting persists and takes effect without relaunch (or says "applies to next play")
- [ ] Storage numbers match the file system within 5 %
- [ ] Purging audio keeps playback working (re-synthesises)
- [ ] Matches `design/index.html` › Product screen blueprints › Settings and storage — same order, same states, tonal separation without borders

## Notes

Say where a setting applies. A global default that silently does not affect a book with an override is the most common settings complaint in readers.

## Decisions (2026-11-23)

- If T050 ships the custom voice as Experimental, put its on/off control under
  Narration, default off, with a plain-language quality caveat. Do not bury it in
  Developer or hide it behind a disabled row.
- The macOS pairing / streaming mode, when it exists, is a separate Narration
  section with “on this iPhone” vs “from my Mac” and an offline fallback note.
