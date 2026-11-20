# T018 — Add the metadata editor

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 017 |
| Unblocks | 019, 020 |
| Status | `todo` |

**Objective.** Title, author, language, encoding override and cover can be corrected after import.

## Files

- Create: `BookReader/Features/Library/MetadataEditorView.swift`
- Modify: `BookReader/Ingestion/ImportService.swift` (re-extract entry point)

## Steps

1. Sheet with `FLXFormField`s: title, author, source language (`FLXPicker` over en/uk/de/fr/es/pl), encoding (`FLXPicker`: Auto, UTF-8, CP1251, CP866, UTF-16), category assignment.
2. Changing the encoding re-runs extraction on the stored source file and rewrites `text.json`; show a confirmation with the resulting sentence count before committing.
3. Changing title regenerates the placeholder cover only if no embedded cover exists.
4. Save = `FLXButton("Save", variant: .primary)`; Cancel = `.secondary`.

## Verification

- [ ] Editing the title updates the grid without relaunching
- [ ] Switching a CP1251 book from Auto to CP1251 fixes mojibake in the reader
- [ ] Re-extraction preserves reading progress when chapter/sentence counts are unchanged

## Notes

Re-extraction can renumber sentences. If counts differ, reset progress to the start of the same chapter and tell the user — silently keeping a stale sentence index lands them mid-paragraph.
