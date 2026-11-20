# T017 — Build the library grid with generated covers

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 016 |
| Unblocks | 018, 023, 024 |
| Status | `blocked` — code complete; physical frame run waits for the iPhone to come online |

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
- Create (DEBUG verification): `BookReader/Features/Library/ScrollBenchmark.swift`

## Steps

1. `LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)])`, tile = `FLXCard` with a 2:3 cover, title (`subheadline`, 2 lines), author (`caption`, `mutedForeground`).
2. Placeholder cover: `hash(title)` picks a hue in the emerald→charcoal range, gradient background, serif initials, title in `caption`.
3. Render covers off the main thread into a thumbnail cache keyed by `bookID + updatedAt`.
4. Progress ring overlay bottom-trailing when `progress != nil`; `FLXBadge` "Done" when finished.
5. Long-press → context menu (Open, Edit metadata, Move to category, Delete).

## Verification

- [ ] 60 books scroll without dropped frames on a physical iPhone
  **Blocked on device connectivity.** Signing now works (`security find-identity` → `Apple Development: Dmitry Danilov`; `xcodebuild -destination 'generic/platform=iOS'` → `BUILD SUCCEEDED`), but `devicectl` reports the iPhone 14 as `unavailable` / `tunnelState: unavailable` and there is no USB device attached. The device build is ready.
  The DEBUG harness is ready: with `BOOKREADER_SCROLL_BENCH=1` and ≥60 books, `LibraryView` scrolls to the end and back over 15 s while `ScrollBenchmark` records every `CADisplayLink` interval and exits. Simulator run: `[T017BENCH] frames=941 seconds=15.67 avgFPS=60.0 hitchesOver20ms=0 maxFrameMs=16.7`. Connect/unlock the iPhone, then run the same seeded launch and replace this line with the physical output.
  Simulator UI evidence: 60 books, 60 folders, two real covers; the grid scrolls to mid-list — [`017-library-grid.png`](../docs/evidence/017-library-grid.png), [`017-library-grid-scrolled.png`](../docs/evidence/017-library-grid-scrolled.png).
- [x] Covers render in < 150 ms after first paint; no `UIImage(contentsOfFile:)` on the main thread
  `xcodebuild test … -only-testing:BookReaderTests/LibraryGridTests` → `T017 thumbnail first decode: 29.140916 ms`, `T017 thumbnail cached read: 0.008875 ms`, 5 tests passed. The fixture is a 2400×3600 JPEG; ImageIO downsamples to 600 px in the `ThumbnailCache` actor. `grep -rn 'UIImage(contentsOfFile:' BookReader` → no matches. Covers use `.task(id: bookID + updatedAt)` and never decode in `body`.
- [x] Deleting from the context menu removes the row and the files on disk
  Long-press opens Open · Edit metadata · Move to category · Delete ([`017-context-menu.png`](../docs/evidence/017-context-menu.png)); the destructive confirmation names the files ([`017-delete-confirm.png`](../docs/evidence/017-delete-confirm.png)). Confirming "Delete book" changed `select count(*) from ZBOOK` from 60 → 59 and `Books/` directories from 60 → 59 ([`017-deleted.png`](../docs/evidence/017-deleted.png)). `LibraryGridTests.deletingBookRemovesRowAndFiles` asserts row + folder removal, and `deletingBookLeavesAnUnrelatedDirectoryAlone` guards the path check.
- [x] Matches `design/index.html` › Product screen blueprints › Library — same order, same states, tonal separation without borders
  Two-column adaptive grid (three on iPad) at 2:3, title `subheadline` capped at two lines, author `caption` in `mutedForeground`, card fill `#1B1B1B` on `#121212`, no stroke or shadow. Deterministic emerald→charcoal placeholder with serif initials and `caption` title; progress ring bottom-trailing and milk "Done" badge. Evidence: [`017-library-grid.png`](../docs/evidence/017-library-grid.png), [`017-library-grid-scrolled.png`](../docs/evidence/017-library-grid-scrolled.png), [`017-placeholder-cover.png`](../docs/evidence/017-placeholder-cover.png), [`017-progress-and-done.png`](../docs/evidence/017-progress-and-done.png).
  Full suite: `xcodebuild test` → 61 tests in 11 suites passed, `TEST SUCCEEDED`; `Scripts/design-lint.sh` → `design-lint: clean`.

## Notes

Never decode full-size covers in `body`. Thumbnails must be pre-rendered into the cache, or scrolling a 60-book library will stutter on any device.
