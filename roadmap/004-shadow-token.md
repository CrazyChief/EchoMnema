# T004 — Add the FLXShadow token and `.flxShadow` modifier

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 003 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Emerald glow becomes the app's only elevation vocabulary.

## Files

- Create: `BookReader/DesignSystem/Tokens/FLXShadow.swift`

## Steps

1. Paste the `FLXShadow` / `FLXShadowLevel` / `FLXShadowModifier` code from docs/03-design-spec.md §3 verbatim.
2. Add a preview surface with one card per level (`.none`, `.soft`, `.glow`, `.glowStrong`).

## Verification

- [ ] Build succeeds; the four levels are visually distinct against `#121212`
- [ ] `grep -rn ".shadow(" BookReader/Features` returns nothing — all elevation goes through `flxShadow`

## Notes

`.shadow` on a view without an opaque fill traces the glyphs instead of the shape. Always apply `.flxShadow` to a view that already has its emerald/milk fill plus `clipShape`.
