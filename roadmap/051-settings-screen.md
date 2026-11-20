# T051 — Build the settings screen

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 032, 037, 044 |
| Unblocks | 052, 055 |
| Status | `todo` |

**Objective.** Global defaults and per-book overrides are reachable and honest about storage.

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

## Notes

Say where a setting applies. A global default that silently does not affect a book with an override is the most common settings complaint in readers.
