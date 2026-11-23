# T052 — Storage accounting and cache purges

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 043, 051 |
| Unblocks | — |
| Status | `todo` |

**Objective.** The caches are bounded, measurable and purgeable without losing books or progress.

## Files

- Create: `BookReader/Domain/StorageManager.swift`
- Test: `BookReaderTests/StorageManagerTests.swift`

## Steps

1. Walk `Audio/`, `Translations/`, `Models/` and report sizes per category and per book.
2. Enforce caps: audio 500 MB LRU, translations per-book unbounded-but-purgeable, models by explicit deletion.
3. Purge APIs: `purgeAudio(bookID?)`, `purgeTranslations(bookID?)`, `purgeAllCaches()` — never touch `Books/`.
4. Tests: fill a fake cache past the cap, assert eviction order is oldest-first and progress/text untouched.

## Verification

- [ ] Cap enforcement keeps the app under 1 GB of cache after a 6-hour listening session
- [ ] Purging while playing does not interrupt playback (current sentence stays in memory)
- [ ] Reported sizes match `du -sh` of the same folders

## Notes

Purge must skip files currently queued in the audio graph — deleting a scheduled buffer's source file mid-playback is fine on disk but confusing to debug if you also delete the in-memory copy.

## Decisions (2026-11-23)

- Count each imported custom voice (ONNX + tokens + config, ~77 MB for the T047
  reference) under Models storage, not cache. Do not let `purgeAllCaches()` delete
  a voice; only an explicit voice deletion removes it.
- If a voice is deleted while a book uses it, the audio cache for that book may
  stay; playback falls back to preset and re-synthesises. Report the reclaimable
  size before deleting.
