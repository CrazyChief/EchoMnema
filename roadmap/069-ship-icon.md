# T069 — Ship the chosen icon and the in-app mark

| | |
|---|---|
| Phase | P11 — Identity |
| Depends on | 068, 051 |
| Unblocks | — |
| Status | `todo` |

**Objective.** The app ships with the chosen mark as a single 1024 PNG app icon — no alpha, no legacy sizes — plus the in-app placements the design system allows, and both design documents record how the mark may and may not be used.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Iconography* · *Foundations and tokens › Color* · *Product screen blueprints › Settings and storage*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Modify: `EchoMnema/Resources/Assets.xcassets/AppIcon.appiconset/Contents.json` + add `Icon-1024.png`
- Modify: `design/index.html` (Brand section: the mark, clear space, minimum size, forbidden placements)
- Modify: `docs/03-design-spec.md` (mark usage rules)
- Modify: `EchoMnema/Features/Settings/SettingsView.swift` (About row: 56 pt mark)
- Modify: `docs/10-future-improvements.md` (log the layered-icon decision as FI-08)

## Steps

1. Export the chosen direction to a **1024×1024 PNG with no alpha channel** — an alpha-bearing icon is rejected by asset validation and renders badly on the home screen. Flatten onto the icon's own background colour.
2. Fill the single universal 1024 slot that `Contents.json` already declares. Do not add legacy sizes: Xcode derives them, and hand-added sizes drift from the master.
3. In-app placement, using the mark the owner picked and nothing new: a 56 pt mark in the Settings/About row beside “EchoMnema · on-device narration and translation”, and in the empty library state if the direction survives at small size there (its in-situ render from 068 is the answer — do not guess).
4. Encode the usage rules where a future agent will find them: clear space of at least 25 % of the mark's height, minimum 24 pt in-app and 29 pt as an icon, monochrome emerald-on-charcoal allowed, and **never on an emerald fill** — the mark's own field is charcoal, so on emerald it vanishes. State the rule in `docs/03-design-spec.md` and in the Brand section of `design/index.html`.
5. Launch screen: `UILaunchScreen` uses `UIColorName = LaunchBackground`. Confirm that colour still matches the icon's field so launch does not flash a different black, and record both hex values in the evidence.
6. Log the deferred polish: layered `Icon Composer` `.icon` with dark/tinted/clear variants is **not** in this pass (owner decision 2026-11-24, PNG only) — add it to `docs/10-future-improvements.md` as FI-08 with the revisit trigger.
7. Verify on a clean install, not an upgrade: delete the app from the phone first, or iOS may keep the cached icon.

## Verification

- [ ] Home screen shows the chosen icon on the iPhone 14 after a clean install (screenshot; include the tinted appearance if the device offers it)
- [ ] `sips -g hasAlpha EchoMnema/Resources/Assets.xcassets/AppIcon.appiconset/Icon-1024.png` reports `hasAlpha: no`
- [ ] The Settings/About screen shows the 56 pt mark and that screen still has exactly one emerald fill (screenshot)
- [ ] `docs/03-design-spec.md` and the Brand section of `design/index.html` both record clear space, minimum sizes and the never-on-emerald rule; `Scripts/design-lint.sh` passes
- [ ] Launch background and icon field hex values match (record both)
- [ ] FI-08 is present in `docs/10-future-improvements.md` with the decision and its revisit trigger

## Notes

One asset, one slot, no alpha. The temptation is to hand-build every legacy size and a dark variant; that is how icon sets rot. The layered-icon path is logged as future work, not improvised here.
