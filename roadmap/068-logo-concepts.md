# T068 — Render three logo directions for the owner to pick

| | |
|---|---|
| Phase | P11 — Identity |
| Depends on | 066, 003 |
| Unblocks | — |
| Status | `done` |

**Objective.** Three logo directions for EchoMnema exist as real rendered images at icon size, at 29 pt, desaturated, and in situ — with a written rationale and a recommendation — so the owner chooses from renders instead of imagining them.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Iconography* · *Foundations and tokens › Color* · *Foundations and tokens › Typography*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `design/brand/concept-a-echo-arcs.svg` + `.png` (1024, 60 pt, 29 pt, tinted, in-situ)
- Create: `design/brand/concept-b-mnema-knot.svg` + `.png` (same set)
- Create: `design/brand/concept-c-waveform-bookmark.svg` + `.png` (same set)
- Create: `design/brand/comparison.png` (the three side by side)
- Create: `design/brand/README.md` (rationale, constraints check, recommendation, empty Decision line)

## Steps

1. Three directions, as the owner specified: **(A) echo arcs** — concentric arcs leaving a page spine, sound made visible; **(B) mnema knot** — one continuous line looping back on itself, memory as return; **(C) waveform bookmark** — a bookmark ribbon whose edge is a voice waveform.
2. For each direction produce the full set, because an icon that only works at 1024 is not an icon: 1024×1024 master on the charcoal field `#121212`, a 60 pt render, a **29 pt** render (the smallest place iOS draws it), a desaturated render simulating the iOS 26 tint, and an in-situ render (home-screen grid plus the app's own Now Playing sheet).
3. Emerald `#10B981` on charcoal is the palette. Emerald is the light in this system and there is one fill per surface, so the mark must read as a single figure, not as a gradient, bevel, glow or glass stack. No lettering in the mark: at 29 pt it turns to mush.
4. Vector first — SVG is the master, PNG is derived at exact pixel sizes (no upscaling). Every direction must survive being looked at at 29 pt; state in the README what survives (silhouette? stroke weight? the arc rhythm?) and what disappears.
5. Check the tint case honestly: iOS 26 may render the icon monochrome-tinted. A mark that depends on two tones will flatten into a blob, so each direction needs a single-tone reduction that still reads.
6. Write a one-line rationale per direction plus a recommendation, and note which of the three is cheapest to keep legible at small sizes. Leave a `Decision:` line empty for the owner.
7. Do not wire anything into the app in this task: no `AppIcon` changes, no launch screen, no in-app placement. Those are 069 and depend on the pick. The project must build and run identically before and after.

## Verification

- [x] Three directions exist, each as SVG master plus 1024, 60 pt, 29 pt, desaturated and in-situ PNGs
  — `ls design/brand` gives, per direction, `concept-X.svg` + `-1024.png` (1024×1024), `-180.png` (60 pt @3x), `-87.png` (29 pt @3x), `-tinted-1024.png`, `-tinted-87.png`, `-insitu.png` (1295×1462); PNG sizes verified with Pillow
- [x] `design/brand/comparison.png` shows all three at icon size side by side
  — 1200×500, each mark at 87 px in a colour row and a tint row, labelled A/B/C
- [x] Each direction is legible at 29 pt — the README states what survives and what does not, per direction
  — A: spine 7.8 px + three 7.1 px bands with 5.6 px gaps all survive; B: 7.5 px coil with 6.1 px turn gaps survives, the single-line reading does not; C: bookmark + 11.4 px notch survive, the waveform becomes a 3.7 px saw edge (design/brand/README.md, per-direction sections)
- [x] Each direction has a single-tone reduction that still reads (this is the tint check)
  — every mark is one flat emerald fill, so the luminance reduction changes no structure; the tint row of `comparison.png` shows three distinct silhouettes at 87 px
- [x] `design/brand/README.md` holds the rationale, the recommendation and an empty `Decision:` line with today's date
  — one-line rationale per direction, recommendation A with the cheapest-to-keep-legible note for C, closing line `Decision: ______________________________________  ·  2026-11-26`
- [x] The app bundle and `Assets.xcassets` are unchanged (`git status` shows no app changes)
  — `git status --porcelain` → `?? design/brand/` only; `bash Scripts/design-lint.sh` → `design-lint: clean`, exit 0

## Notes

The owner is choosing a mark, not approving art. Judge each direction by the 29 pt and tinted renders, not by the 1024 — that is where icons actually live.
