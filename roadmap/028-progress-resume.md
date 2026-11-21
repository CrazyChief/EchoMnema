# T028 — Persist and resume exact position

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 026, 027, 030 |
| Unblocks | — |
| Status | `blocked` |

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

- [ ] Force-quit mid-sentence → relaunch → Continue resumes the same sentence (±0.5 s offset)
  **Blocked on T030.** Sentence-level resume is proven: killed without pause at 25 s while sentence 005 (index 4) was active; the row was `(chapter 0, sentence 4, audio 0.0, finished 0)` and relaunch opened 005 on the same 35 % line ([`028-before-kill.png`](../docs/evidence/028-before-kill.png), [`028-after-relaunch.png`](../docs/evidence/028-after-relaunch.png)). The half-second requirement is **not** proven: `0.0 s` is the sentence boundary, and the `2.4 s` within-sentence value is injected by a unit test, not produced by playback. T030's `PlaybackTimeline` must feed `ReaderView.audioOffset` before this box can be ticked.
- [x] Progress survives purging the audio cache
  Emptied the app's `Library/Caches` while terminated and relaunched: the row stayed `(0, 4, 0.0)` and the reader reopened 005 ([`028-after-cache-purge.png`](../docs/evidence/028-after-cache-purge.png)). `purgingTheAudioCacheLeavesProgressAlone` asserts the same rule.
- [x] Progress survives a re-import of the identical file
  Imported a byte-identical copy after the kill: `ZBOOK` count stayed 1, progress stayed `(0, 4, 0.0)`, and 005 reopened ([`028-after-reimport.png`](../docs/evidence/028-after-reimport.png)). `reimportingTheSameFileKeepsSavedProgress` covers the duplicate import path.
- [x] Matches `design/index.html` › Product and experience principles › Sentence-level continuity — same order, same states, tonal separation without borders
  Detail shows primary "Continue from 4%" then secondary "Start over" with one emerald fill and no borders ([`028-resume-prompt.png`](../docs/evidence/028-resume-prompt.png)); the library ring carries the same 4 % ([`028-library-ring.png`](../docs/evidence/028-library-ring.png)), and the finished book drops to "Listen" ([`028-finished.png`](../docs/evidence/028-finished.png)). `Scripts/design-lint.sh` → `design-lint: clean`; full suite → **120 tests in 19 suites passed**, `TEST SUCCEEDED`. Full run notes: [`028-progress-resume.txt`](../docs/evidence/028-progress-resume.txt).

## Notes

Persist on the background notification, not only on pause — a swipe-up kill never calls `pause()`, and losing 20 minutes of position is the most annoying possible bug in this app.

Implementation note: `ReaderView.audioOffset` is the playback inlet; pause and background write it through `ProgressStore.commit(audioOffset:)`. The T027 voice harness has no within-sentence clock, so the simulator run stores the boundary value (0.0 s); T030 supplies the live offset without changing this path.

**Blocked:** T030 (`PlaybackTimeline`) is required for the ±0.5 s mid-sentence verification. Do not merge this branch until T030 exists and a background commit stores a real offset that survives relaunch. The remaining three boxes are satisfied.
