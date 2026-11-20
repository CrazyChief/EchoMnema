# T043 — Persistent translation cache

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 042 |
| Unblocks | 052 |
| Status | `todo` |

**Objective.** Re-listening never re-translates, and changing the prompt invalidates deliberately.

## Files

- Create: `BookReader/Translation/TranslationCache.swift`
- Test: `BookReaderTests/TranslationCacheTests.swift`

## Steps

1. Key: `sha256(sentenceText + engineID + targetLang + promptHash)`; store as a small SQLite/file map per book under `Application Support/Translations/<bookID>/`.
2. Bound growth: keep a window of the last N chapters translated (default all, purgeable from settings).
3. API: `get(key)`, `put(key, text)`, `invalidate(promptHash:)`, `purge(bookID)`.
4. Tests: put/get round-trip across container reloads; prompt change misses; purge removes files.

## Verification

- [ ] Second playback of a chapter performs zero engine calls (assert via fake engine counter)
- [ ] Changing `extraPrompt` re-translates from the cursor with a warning
- [ ] Purging translations does not touch book text or progress

## Notes

Include `promptHash` in the key, or the user edits their extra prompt, sees no change, and concludes the app ignores it.
