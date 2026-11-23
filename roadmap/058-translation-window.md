# T058 — Translate only the reading window, never the chapter

| | |
|---|---|
| Phase | P8 — Narration quality |
| Depends on | 045 |
| Unblocks | — |
| Status | `done` |

**Objective.** In translated mode the app translates the current sentence plus the next two and translates the rest on demand as the cursor advances — so opening a 380-page PDF no longer starts translating the whole document.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Reader* · *Product and experience principles › Sentence-level continuity*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Modify: `BookReader/Features/Reader/ReaderView.swift` (the `for sentence in sentences` loop at ~422)
- Modify: `BookReader/Domain/TranslationPrefetcher.swift` (bounded display window, cancel on cursor move)
- Create: `BookReaderTests/TranslationWindowTests.swift`

## Steps

1. Root cause: `ReaderView` builds `sentences = chapter.paragraphs.flatMap(\.sentences)` and then awaits `prefetcher.awaitNext` for **every** element of that array. A PDF imports as a single chapter (task 064), so "the chapter" is the whole book — exactly the symptom reported from the device.
2. Replace the loop with a bounded window of current + 2 sentences: translate those, render them, and re-arm the window whenever the spoken or tapped cursor advances. The prefetcher's 12-sentence lookahead is for narration continuity and stays; the display window is smaller and independent.
3. Cancel the window task when the reader is left, the display mode changes, or the cursor jumps. No in-flight translation may land in another chapter's dictionary.
4. Preserve cache reuse: re-visiting a sentence comes from `TranslationCache` with zero engine calls, and a prompt-hash change still invalidates exactly as it does today.
5. Keep the loading state honest (design contract): a sentence whose translation is not ready shows the shimmer/placeholder already specified, not an empty line and not a spinner over the text.

## Verification

- [x] With `debug/books/48 законів влади.pdf` in translated mode, opening the reader issues exactly 3 translation engine calls (from the log), not one per sentence
  581-page PDF → 1 chapter / 12 978 sentences. Window arm `start=0:0 count=3`; the one-prompt-per-sentence engine logs `open_calls=3`, the array engine batches the same three sentences into one call (`sentences=3`). Only three sentences enter translation. Output in [`../docs/evidence/058-translation-window.txt`](../docs/evidence/058-translation-window.txt).
- [x] Advancing the cursor by 10 sentences performs 10 window translations and no full-chapter sweep — the call count is in the evidence
  `T058 advance windows=10 engine_calls=13 translated=13 sweep=false` and
  `T058 pdf ... open_calls=3 advance_10_calls=10 total_calls=13 sweep=false`.
  Only `s0 … s12` were translated; the simulator timeline shows one call for each sentence entering the window.
- [x] Leaving the reader mid-window leaves no running task (`TranslationPrefetcher.cancel()` observed)
  `T058 window cancelled generation=1 pending=1` then
  `cancel in_flight=1 waiter_resumed=true stored_after_cancel=nil` in `TranslationWindowTests`.
- [x] Re-opening the chapter serves the same 3 sentences from cache: zero engine calls
  Simulator relaunch: `T058 window arm chapter=0 start=0:31 count=3` with **0** `engine_call` lines; the window starts at the saved position. Test: `T058 reopen first_calls=3 second_calls=0`.
- [x] Changing the prompt still warns about re-translation and repopulates only the window
  `T058 prompt old_cache=nil rebuilt_window=3 engine_calls=3`; `promptChanged == true`. The existing toast path in `invalidateTranslations` is unchanged and in-memory translations are dropped so no old-prompt text survives.

## Notes

The 12-sentence lookahead is not the problem. The bug is the display loop treating a chapter as a unit — and on a PDF, a chapter is a book.
