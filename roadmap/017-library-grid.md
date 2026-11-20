# T017 — Build the library grid with generated covers

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 016 |
| Unblocks | 018, 023, 024 |
| Status | `todo` |

**Objective.** Imported books appear as a 2-column cover grid at 60 fps, with a deterministic placeholder cover when the file has none.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Library* · *Components and states › Book tile* · *Brand asset protocol › Honest missing-cover placeholder*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Library/LibraryView.swift`
- Create: `BookReader/Features/Library/BookTile.swift`
- Create: `BookReader/Features/Library/CoverPlaceholder.swift`
- Create: `BookReader/Features/Library/ThumbnailCache.swift`

## Steps

1. `LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)])`, tile = `FLXCard` with a 2:3 cover, title (`subheadline`, 2 lines), author (`caption`, `mutedForeground`).
2. Placeholder cover: `hash(title)` picks a hue in the emerald→charcoal range, gradient background, serif initials, title in `caption`.
3. Render covers off the main thread into a thumbnail cache keyed by `bookID + updatedAt`.
4. Progress ring overlay bottom-trailing when `progress != nil`; `FLXBadge` "Done" when finished.
5. Long-press → context menu (Open, Edit metadata, Move to category, Delete).

## Verification

- [ ] 60 books scroll without dropped frames on a physical iPhone
- [ ] Covers render in < 150 ms after first paint; no `UIImage(contentsOfFile:)` on the main thread
- [ ] Deleting from the context menu removes the row and the files on disk
- [ ] Matches `design/index.html` › Product screen blueprints › Library — same order, same states, tonal separation without borders

## Notes

Never decode full-size covers in `body`. Thumbnails must be pre-rendered into the cache, or scrolling a 60-book library will stutter on any device.
