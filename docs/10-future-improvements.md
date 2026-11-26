# 10 — Future improvements and deferred scope

**Rule.** Anything deliberately not built goes here, dated, with the reason and the trigger that should bring it back. Nothing is deleted from this file — a superseded entry gets a `Superseded` line instead. Roadmap tasks link to the entry number (`FI-nn`) instead of carrying the deferral in their own text, so there is exactly one place to read what is missing and why.

Started **2026-11-23**, from the field-fix pass (roadmap tasks 056–065).

| # | Date | Item | Why it waits | Revisit when |
|---|---|---|---|---|
| FI-01 | 2026-11-23 | **Number reading beyond the first cut** — ordinals (`5-й`, `XXI`), currency, clock times, ranges (`1945–1950`), full gender agreement beyond `один/одна` and `два/дві` | T057 implements cardinals, decimals, scale pluralisation and the 1/2 gender heuristic only; everything else needs a morphology table that would double the task | A book is read aloud whose headings or body carry ordinals, money, times or ranges and it sounds wrong |
| FI-02 | 2026-11-23 | **EPUB and FB2 import fixes** | No failing file. Both formats carry real chapter structure and no running heads, so nothing in F17 applies yet | An EPUB or FB2 file imports with visible structure faults (headers, lost chapters, broken words at line ends) |
| FI-03 | 2026-11-23 | **Print-faithful pagination** — pages laid out exactly as the printed book | T065 paginates the reflowed text, so page breaks depend on type size and screen; matching print requires a fixed type size plus the PDF's own text bounds per page | A reader needs to cite printed page numbers while the type size stays changeable |
| FI-04 | 2026-11-23 | **Scanned / OCR PDFs** | T063's zone rules and T064's outline-first chaptering both assume a text layer; an OCR'd scan has none and would import empty or gibberish | A scanned book is imported and loses text |
| FI-05 | 2026-11-23 | **Custom voice (cloning / fine-tune)** | Deferred by owner on quality grounds; T047's Piper gate failed on Ukrainian output. Details in [`06-voice-finetune.md`](06-voice-finetune.md), tasks T048–T050 stay blocked | A Supertonic 3 cloning or fine-tune path with Ukrainian output worth listening to exists |
| FI-06 | 2026-11-23 | **De-hyphenation for languages other than Ukrainian/Russian** | T056's lowercase-letter rule is script-agnostic but its test table is Cyrillic-first; Latin compounds (`self-\nesteem`) behave the same way and are covered, but German `Silbentrennung` and similar are untested | A non-Cyrillic book narrates with a broken word |
| FI-07 | 2026-11-23 | **PDF chapter detection beyond outline and headings** | T064 accepts outline first, heading heuristic second, nothing third. Books with unnumbered decorative headings will import as one chapter | A repeated need: a PDF whose chapters are not detected and cannot be fixed by extending the heading shapes |
| FI-08 | 2026-11-24 | **Layered `Icon Composer` icon** — dark, tinted and clear variants on top of the flat 1024 PNG | Owner chose a single 1024 PNG master: works from iOS 17 up, zero tooling risk, and iOS 26 tints it automatically | The flat icon looks wrong next to system apps that adapt, or an App Store submission asks for the layered asset |
| FI-09 | 2026-11-24 | **Rescuing the pre-rename library** — books, positions and models from the old pre-rename bundle container | The new bundle ID means a new container; the owner accepted a fresh start. The old app remains installed until the new build is verified, so the data still exists | The old library turns out to be worth keeping: pull `Application Support/{Models,Audio}` and the SwiftData store out of the old container before deleting that app |

## Entries in detail

### FI-01 — Number reading (owner decision, 2026-11-23)

Owner's words: *"let's cover cardinals, decimals, scale pluralisation, and feminine одна/дві by a suffix heuristic for now. Then will improve."* So T057 ships exactly that, and its known gaps are listed here rather than half-implemented. The suffix heuristic is a heuristic: it reads the word after the numeral and picks feminine for `-а`/`-я` endings unless the word is in the masculine exception list (суддя, Ілля, Микола). A book will eventually contradict it — that is the revisit trigger, not a reason to build a morphology dictionary now.

### FI-03 — Print-faithful pagination (owner decision, 2026-11-23)

Owner chose **page flip** over page-awareness for the reader. T065 delivers a paginated reading mode with its own page breaks: page N of M at the current type size, turning by tap or swipe, narration turning the page itself. That page number is *not* the printed page number, and the UI will never pretend otherwise — the printed source page from T062 stays a secondary label. Matching print exactly is a different problem (fixed metrics, printed bounds) and waits here.

### FI-08 — Layered icon (owner decision, 2026-11-24)

Owner's words: *"1024 px PNG master only — works from iOS 17 up, auto-tints on iOS 26, zero tooling risk."* T069 shipped exactly that on 2026-11-26: the flat Echo-arcs 1024 PNG, no alpha, one universal slot. A hand-built multi-variant icon set is how icon sets rot, so the layered path waits here rather than being improvised.

### FI-09 — The old container (owner decision, 2026-11-24)

The rename changes the bundle ID, so iOS treats EchoMnema as a new app and the old container is no longer read. Nothing is destroyed by the rename itself: the container stays on disk while the old app is installed. This entry exists so that "my old library is gone" has a documented answer — and so nobody deletes the old app before deciding.

### FI-05 — Custom voice

The full reasoning, measurements and the gate that failed live in [`06-voice-finetune.md`](06-voice-finetune.md). This entry exists so the deferral is visible from the roadmap side without reading a report.
