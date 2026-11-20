# T004 — Add the FLXShadow token and `.flxShadow` modifier

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 003 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Emerald glow becomes the app's only elevation vocabulary.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Foundations and tokens › Elevation: glow, not gray shadow*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/DesignSystem/Tokens/FLXShadow.swift`
- Create: `Scripts/design-lint.sh`

## Steps

1. Paste the `FLXShadow` / `FLXShadowLevel` / `FLXShadowModifier` code from docs/03-design-spec.md §3 verbatim.
2. Add a preview surface with one card per level (`.none`, `.soft`, `.glow`, `.glowStrong`).
3. Write `Scripts/design-lint.sh`: grep the app target for the banned patterns in `docs/03-design-spec.md` §8.1 — `variant: .outline`, `Color(red:`, `.font(.system(` outside `DesignSystem/` and `FLXReading`, `.shadow(`, `.overlay(RoundedRectangle…stroke`, `.border(` — and exit non-zero with the offending file and line. Wire it as the **first** Run Script build phase so a violation fails the build instead of being caught by eye.

## Verification

- [ ] Build succeeds; the four levels are visually distinct against `#121212`
- [ ] `grep -rn ".shadow(" BookReader/Features` returns nothing — all elevation goes through `flxShadow`
- [ ] The build fails after introducing a literal `Color(red:` **and** after adding `variant: .outline` (prove both, then revert)
- [ ] Matches `design/index.html` › Foundations and tokens › Elevation: glow, not gray shadow — same order, same states, tonal separation without borders

## Notes

`.shadow` on a view without an opaque fill traces the glyphs instead of the shape. Always apply `.flxShadow` to a view that already has its emerald/milk fill plus `clipShape`.
