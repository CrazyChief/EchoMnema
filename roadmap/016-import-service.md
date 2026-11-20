# T016 — Wire the import pipeline end to end

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 011, 012, 013, 014, 015 |
| Unblocks | 017, 025, 054 |
| Status | `todo` |

**Objective.** A file picked from the document picker lands in the library with parsed text, cover and metadata.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Toasts and errors* · *Components and states › Empty and recovery states*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Ingestion/ImportService.swift`
- Create: `BookReader/Features/Library/ImportButton.swift`
- Test: `BookReaderTests/ImportServiceTests.swift`

## Steps

1. Actor that: copies the file to `Application Support/Books/<id>/source.<ext>` → hashes (`fileSize + sha256(first 64 KB)`) → dedupe check → runs the right importer → writes `text.json` + cover → inserts the `Book` row.
2. `UIDocumentPickerViewController` for `[.epub, .pdf, .plainText, UTType(filenameExtension:"fb2")!]`, `allowsMultipleSelection = true`, security-scoped access wrapped in `startAccessingSecurityScopedResource`.
3. Per-file progress via an `AsyncStream`; failures reported per file (never one generic error).
4. Tests: import 4 fixtures from a temp dir; assert rows, text.json exists, duplicate import returns the existing book id.

## Verification

- [ ] All four formats import from the real picker on device
- [ ] Importing the same file twice does not create a second row
- [ ] A corrupt file leaves no orphan row and no orphan folder
- [ ] Matches `design/index.html` › Components and states › Toasts and errors — same order, same states, tonal separation without borders

## Notes

Copy before parse — the picker's URL is ephemeral and parsing a 200 MB PDF straight from the security-scoped URL will fail intermittently.
