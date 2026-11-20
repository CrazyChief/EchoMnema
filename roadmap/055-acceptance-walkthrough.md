# T055 — Acceptance walkthrough: every requirement verified

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 051, 054 |
| Unblocks | — |
| Status | `todo` |

**Objective.** A script that proves each of R1–R18 works on device, with a pass/fail per line.

## Files

- Create: `docs/09-acceptance.md`

## Steps

1. One numbered check per requirement mapped to its feature (docs/02-features.md traceability table).
2. Each check: precondition, action, expected observable result, and space for pass/fail + notes.
3. Include the hostile cases: CP1251 book, scanned PDF, 600-char sentence, custom voice deleted mid-book, model deleted mid-book, 40-minute background session, 7-day re-sign.
4. Run it end to end and record the actual results.

## Verification

- [ ] Every R1–R18 has a recorded result
- [ ] Any failure is filed as a task, not noted and forgotten

## Notes

This is the document that decides whether the project is done. A green build is not acceptance; a book you actually listen to for an hour is.
