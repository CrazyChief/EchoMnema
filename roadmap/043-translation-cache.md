# T043 — Persistent translation cache

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 042 |
| Unblocks | 052 |
| Status | `done` |

**Objective.** Re-listening never re-translates, and changing the prompt invalidates deliberately.

## Files

- Create: `BookReader/Translation/TranslationCache.swift`
- Create: `BookReader/Features/Reader/TranslationInstructionsSheet.swift`
- Modify: `BookReader/Features/Reader/ReaderView.swift`
- Modify: `BookReader/Domain/TranslationPrefetcher.swift`
- Test: `BookReaderTests/TranslationCacheTests.swift`

## Steps

1. Key: `sha256(sentenceText + engineID + targetLang + promptHash)`; store as a small SQLite/file map per book under `Application Support/Translations/<bookID>/`.
2. Bound growth: keep a window of the last N chapters translated (default all, purgeable from settings).
3. API: `get(key)`, `put(key, text)`, `invalidate(promptHash:)`, `purge(bookID)`.
4. Tests: put/get round-trip across container reloads; prompt change misses; purge removes files.

## Verification

- [x] Second playback of a chapter performs zero engine calls (assert via fake engine counter)
  `secondPlaybackOfAChapterPerformsZeroEngineCalls`: 20 sentences translated,
  then a fresh engine/prefetcher/cache instance replays them with
  `second_engine_calls=0` (`first_engine_calls=20`).
- [x] Changing `extraPrompt` re-translates from the cursor with a warning
  `changingExtraPromptRetranslatesFromTheCursor`: `start` with the new prompt
  sets `promptChanged=true`, drops the old-prompt entries, and the cursor
  sentence goes back to the engine (`re-translated=s5`). User path: Reader ›
  Translation instructions saves the prompt, invalidates the cache and shows
  the "Instructions changed / Translations are being rebuilt from your current
  sentence." toast ([screenshot](../docs/evidence/043-translation-warning.png)).
- [x] Purging translations does not touch book text or progress
  `purgeRemovesTranslationsButNotBookTextOrProgress`: `Books/<bookID>/text.json`
  and the saved `ReadingProgress` row (1/7, 1.5 s) survive `purge`.

Output in [`docs/evidence/043-translation-cache.txt`](../docs/evidence/043-translation-cache.txt):
6 tests passed, full suite 222 tests passed, `design-lint: clean`.

## Notes

Include `promptHash` in the key, or the user edits their extra prompt, sees no change, and concludes the app ignores it.

The prompt-change warning is `TranslationPrefetcher.promptChanged`, set by
`start` when `invalidate(promptHash:)` dropped stale entries; T045's narration
pipeline consumes it. The reader's Translation instructions sheet uses the same
invalidation and shows the `FLXToast` immediately. `TranslationPrefetcher`
gained an optional `cache:` parameter, so T045 constructs it with the book's
`TranslationCache`.
