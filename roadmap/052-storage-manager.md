# T052 — Storage accounting and cache purges

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 043, 051 |
| Unblocks | — |
| Status | `done` |

**Objective.** The caches are bounded, measurable and purgeable without losing books or progress.

## Files

- Create: `BookReader/Domain/StorageManager.swift`
- Modify: `BookReader/Features/Settings/SettingsSections.swift` (storage rows use it)
- Test: `BookReaderTests/StorageManagerTests.swift`

## Steps

1. Walk `Audio/`, `Translations/`, `Models/` and report sizes per category and per book.
2. Enforce caps: audio 500 MB LRU, translations per-book unbounded-but-purgeable, models by explicit deletion.
3. Purge APIs: `purgeAudio(bookID?)`, `purgeTranslations(bookID?)`, `purgeAllCaches()` — never touch `Books/`.
4. Tests: fill a fake cache past the cap, assert eviction order is oldest-first and progress/text untouched.

## Verification

- [x] Cap enforcement keeps the app under 1 GB of cache after a 6-hour listening session
  Accelerated equivalent: `sixHourListeningVolumeStaysUnderOneGigabyte` writes
  the 6-hour FakeTTS volume (6 × 3600 s × 88 200 B/s = 1 905 123 328 B) plus a
  10 MB translation cache, then runs the production cap. Real output:
  `before=1905123328 after=521003008 total=531005440 removed=165`. Audio stays
  at 497 MiB and total cache at 507 MiB — under 1 GB. The oldest file is gone,
  the newest remains.
- [x] Purging while playing does not interrupt playback (current sentence stays in memory)
  `purgingAudioWhilePlayingKeepsTheCurrentSentenceInMemory` calls
  `StorageManager.purgeAudio()` mid-playback, finishes the 8-sentence chapter and
  finds the cache repopulated for later sentences.
- [x] Reported sizes match `du -sh` of the same folders
  On the same seeded tree `reportSplitsCachesByCategoryAndBook` asserts the
  report equals allocated bytes, and `du -sk` gives 220 / 44 / 88 KiB for
  Audio / Translations / Models — exactly 225280 / 45056 / 90112 allocated
  bytes. Per-book rows assert against the same folders.

Output in [`docs/evidence/052-storage-manager.txt`](../docs/evidence/052-storage-manager.txt).

## Notes

Purge must skip files currently queued in the audio graph — deleting a scheduled buffer's source file mid-playback is fine on disk but confusing to debug if you also delete the in-memory copy.

## Decisions (2026-11-23)

- Custom voice is deferred (T048–T050). Models storage counts preset models only;
  there is no voice folder or voice-deletion path to account for yet.
