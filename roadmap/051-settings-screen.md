# T051 — Build the settings screen

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 032, 037, 044 |
| Unblocks | 052, 055 |
| Status | `done` |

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

- [x] Every setting persists and takes effect without relaunch (or says "applies to next play")
  Reading is live through `@AppStorage` (24 pt persisted across launch:
  [`051-settings-persist-24pt.png`](../docs/evidence/051-settings-persist-24pt.png)).
  Narration and translation rows say when they apply, and their footnotes name
  the per-book override. `globalTranslationDefaultsYieldToPerBookOverrides`
  proves the global-then-book resolution. Full suite **282 tests in 47 suites
  passed**.
- [x] Storage numbers match the file system within 5 %
  `du -sk` gave 2932 / 1468 / 4884 KiB for audio / translations / models; the
  screen shows 3 MB / 1,5 MB / 5 MB (largest deviation 0.11 %), and
  `storageSizesMatchTheFileSystem` asserts the same measurement.
  [`051-settings-storage.png`](../docs/evidence/051-settings-storage.png).
- [x] Purging audio keeps playback working (re-synthesises)
  `purgingAudioWhilePlayingReSynthesisesTheNextSentence` purges mid-playback and
  reaches the end of an 8-sentence chapter with the cache populated again;
  `purgingOneCacheLeavesTheOthersAndReportsZero` proves the other caches and
  model rows are untouched.
- [x] Matches `design/index.html` › Product screen blueprints › Settings and storage — same order, same states, tonal separation without borders
  Reading → Narration → Translation → Models & storage → About; overrides named;
  storage split with individual sizes and purge confirmations; 7-day signature
  and SideStore copy in About. `FLXCard` tonal steps only, no strokes or shadows.
  `design-lint: clean`. Screens:
  [`051-settings-reading.png`](../docs/evidence/051-settings-reading.png),
  [`051-settings-narration.png`](../docs/evidence/051-settings-narration.png),
  [`051-settings-translation.png`](../docs/evidence/051-settings-translation.png),
  [`051-settings-about.png`](../docs/evidence/051-settings-about.png).

Output in [`docs/evidence/051-settings-screen.txt`](../docs/evidence/051-settings-screen.txt).

## Notes

Say where a setting applies. A global default that silently does not affect a book with an override is the most common settings complaint in readers.

## Decisions (2026-11-23)

- Custom voice is deferred (T048–T050). Do not add a voice on/off control or a
  disabled “My voices” row. Narration lists preset voices only.
- The macOS pairing / streaming mode, when it exists, is a separate Narration
  section with “on this iPhone” vs “from my Mac” and an offline fallback note.
