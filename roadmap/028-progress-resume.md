# T028 — Persist and resume exact position

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 026, 027, 030 |
| Unblocks | — |
| Status | `done` |

**Objective.** Killing the app mid-sentence resumes at the same sentence, within half a second.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product and experience principles › Sentence-level continuity*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Domain/ProgressStore.swift`
- Modify: `BookReader/Features/Library/BookDetailView.swift`, `BookTile.swift`, `LibraryView.swift`
- Modify: `BookReader/Features/Reader/ReaderView.swift`, `Domain/Storage/ModelContainer+App.swift`
- Test: `BookReaderTests/ProgressTests.swift`, `ImportServiceTests.swift`

## Steps

1. Write `(chapterIndex, sentenceIndex, audioOffset)` after every sentence boundary, on pause, and on `scenePhase == .background`.
2. Resume prompt when progress exists: primary "Continue from 24%", secondary "Start over".
3. Progress ring = `sentencesSpoken / totalSentences`; `finished` when the last sentence completes.
4. Tests: simulate advance → background → reload container → assert the same position.

## Verification

- [x] Force-quit mid-sentence → relaunch → Continue resumes the same sentence (±0.5 s offset)
  T030's timeline drove a 5 s/sentence clock; the app was backgrounded at 4.0035 s inside sentence 001 and then terminated. The row stayed `(chapter 0, sentence 0, audio 4.0035, finished 0)` through terminate and relaunch — offset drift **0.0 s**, well inside ±0.5 s ([`028-timeline-before-background.png`](../docs/evidence/028-timeline-before-background.png), [`028-timeline-after-relaunch.png`](../docs/evidence/028-timeline-after-relaunch.png)). The sentence-boundary kill is also covered: row `(0, 4, 0.0)` reopened 005 ([`028-before-kill.png`](../docs/evidence/028-before-kill.png), [`028-after-relaunch.png`](../docs/evidence/028-after-relaunch.png)).
- [x] Progress survives purging the audio cache
  Emptied the app's `Library/Caches` while terminated and relaunched: the row stayed `(0, 4, 0.0)` and the reader reopened 005 ([`028-after-cache-purge.png`](../docs/evidence/028-after-cache-purge.png)). `purgingTheAudioCacheLeavesProgressAlone` asserts the same rule.
- [x] Progress survives a re-import of the identical file
  Imported a byte-identical copy after the kill: `ZBOOK` count stayed 1, progress stayed `(0, 4, 0.0)`, and 005 reopened ([`028-after-reimport.png`](../docs/evidence/028-after-reimport.png)). `reimportingTheSameFileKeepsSavedProgress` covers the duplicate import path.
- [x] Matches `design/index.html` › Product and experience principles › Sentence-level continuity — same order, same states, tonal separation without borders
  Detail shows primary "Continue from 4%" then secondary "Start over" with one emerald fill and no borders ([`028-resume-prompt.png`](../docs/evidence/028-resume-prompt.png)); the library ring carries the same 4 % ([`028-library-ring.png`](../docs/evidence/028-library-ring.png)), and the finished book drops to "Listen" ([`028-finished.png`](../docs/evidence/028-finished.png)). `Scripts/design-lint.sh` → `design-lint: clean`; full suite → **124 tests in 20 suites passed**, `TEST SUCCEEDED`. Full run notes: [`028-progress-resume.txt`](../docs/evidence/028-progress-resume.txt).

## Notes

Persist on the background notification, not only on pause — a swipe-up kill never calls `pause()`, and losing 20 minutes of position is the most annoying possible bug in this app.

Implementation note: `ReaderView.audioOffset` is the playback inlet; pause and background write it through `ProgressStore.commit(audioOffset:)`. The T027 voice harness has no within-sentence clock, so the simulator run stores the boundary value (0.0 s); T030 supplies the live offset without changing this path.

T030 (`PlaybackTimeline`) now supplies the live cursor; `ReaderView.audioOffset` carries it into `ProgressStore.commit(audioOffset:)`.
