# EchoMnema — logo directions (T068)

Three marks, rendered — not described — so the owner picks from pixels. Nothing here is
wired into the app: `Assets.xcassets`, the launch screen and every view are untouched (069
does that, after the pick).

Palette is Ember: emerald `#10B981` on charcoal `#121212`. One fill per icon, flat, no
gradient, bevel, glow, glass or lettering.

## What each file is

| File | What it is |
|---|---|
| `concept-X.svg` | The master. Vector, 1024 × 1024, charcoal field. |
| `concept-X-1024.png` | 1024 px render of the master. |
| `concept-X-180.png` | 60 pt @3x — the home-screen size. |
| `concept-X-87.png` | 29 pt @3x — the smallest place iOS draws an icon. |
| `concept-X-tinted-1024.png`, `-tinted-87.png` | Single-tone reduction: the same artwork reduced to luminance, simulating the iOS 26 tint. Both sizes, because the tint must be judged at 29 pt too. |
| `concept-X-insitu.png` | Home-screen grid (60 pt icon) plus the app's Now Playing sheet with the mark in the cover well. |
| `comparison.png` | All three at 87 px side by side, colour row and tint row. |
| `build.py` | Regenerates every PNG from the SVGs (`python3 design/brand/build.py`, needs `rsvg-convert` + Pillow). |

PNGs are rasterised from the SVG at the target size — never upscaled. The 87 px renders use
the identical vector, with no small-size optical adjustment: that is the honest test.

The in-situ boards are mockups, not the app. They are drawn at 1.5× pt (proportions exact,
absolute scale 1.5×) with a neutral grey wallpaper and neutral tiles for other apps, so the
icon's own charcoal field stays visible as a tile. The mark itself is emerald at 60 pt in
the grid and as the cover lockup; the sheet's progress and volume bars are foreground light (`#ECECEC`),
keeping one emerald figure per screen.

## The three directions

### A · Echo arcs — `concept-a-echo-arcs.svg`

A page spine on the left; three concentric arcs leave it to the right — sound made visible.

- **At 1024:** band stroke 84, spine 92, radius step 150, 65° sweep. Reads as one figure.
- **At 29 pt (87 px):** *survives* — the spine bar (7.8 px) and all three arcs (7.1 px bands,
  5.6 px gaps). The arc rhythm is the identity and it is intact. *Disappears* — nothing
  structurally; only the round end caps soften. The risk is semantic, not optical: at 87 px
  the page reads as a plain bar, so the mark can be mistaken for a volume/signal glyph until
  it is seen larger.
- **Tint:** the three bands stay three bands (see the tint row of `comparison.png`). Nothing
  relies on two tones, so the reduction is lossless.

### B · Mnema knot — `concept-b-mnema-knot.svg`

One continuous line that comes back around itself: a 1.6-turn coil, memory as return.

- **At 1024:** stroke 88, radial step 160; the outer end and the inner curl are the two ends
  of the same line.
- **Design note:** a true crossing (lemniscate) was drawn first and rejected — at 87 px it
  resolves as the numeral eight. The return is carried by the turn instead of by a tie,
  which is the version that survives small.
- **At 29 pt (87 px):** *survives* — the coil: stroke 7.5 px, 6.1 px gap between turns, plus
  the curl inside. *Disappears* — the fact that it is one line. At 87 px it reads as a
  spiral; the continuity is only visible from 180 px up.
- **Tint:** two rings and a curl, all one tone. Reads as a coil, not a blob.

### C · Waveform bookmark — `concept-c-waveform-bookmark.svg`

A bookmark ribbon whose right edge is a voice waveform — five lobes of it.

- **At 1024:** body 328 × 644, wave amplitude 44, five cycles over the upper edge (stopping at
  the notch line so the notch stays clean), notch 134.
- **At 29 pt (87 px):** *survives* — the bookmark silhouette and the notch (11.4 px), the
  strongest silhouette of the three. *Disappears* — the waveform. Amplitude is 3.7 px and a
  cycle is 7.7 px, so at 87 px the edge degrades into a saw-toothed tear rather than a
  readable waveform. What is left is a bookmark with a rough edge; the idea is gone.
- **Tint:** the ribbon and notch still read; the edge is already noise, so the tint costs
  nothing extra.

## Constraints check

| Constraint | Result |
|---|---|
| Emerald `#10B981` on charcoal `#121212` only | Yes — the only two colours in every mark |
| One fill per icon; no gradient, bevel, glow, glass | Yes — one flat emerald shape per SVG |
| No lettering in the mark | Yes — no glyphs at any size |
| Vector first, PNG derived at exact size | Yes — SVG master, rasterised at 1024/180/87, no upscaling |
| Single-tone reduction reads (iOS 26 tint) | Yes for all three — every direction is already one tone, so nothing flattens |
| Legible at 29 pt | A yes (bands and gap survive); B yes as a coil; C yes as a silhouette only |
| No app wiring | Yes — `git status` shows no change under `EchoMnema/` or `Assets.xcassets` |

## Recommendation

**A · Echo arcs.** It is the only direction whose idea is specific to this product rather
than to reading in general: a page with sound leaving it. It is also the only one that keeps
its whole idea at 87 px — the bands and their gaps are sized so that nothing merges, and the
tint costs it nothing. Its weakness is honest: at 29 pt the spine is just a bar, so A needs
its larger sizes to explain itself.

**B** is the most elegant at 1024 and the calmest in a tint, but it loses its one-line story
below 60 pt and can be read as a spiral or a refresh glyph.

**C is the cheapest of the three to keep legible at small sizes** — a solid silhouette with
no thin gaps and no stroke weight to tune, so it never fills in or frays. But what it keeps
is the bookmark, not the voice: its actual idea is the first thing 29 pt destroys. If the
owner's priority is a mark that never breaks, C wins; if it is a mark that says what the app
does, A does.

## Files to look at, in order

`comparison.png` (29 pt, colour + tint) → each `concept-X-insitu.png` → each
`concept-X-1024.png`. Judge from the first two, not the last.

---

Decision: **A · Echo arcs** — owner, 2026-11-26. B and C are closed; 069 ships A.
