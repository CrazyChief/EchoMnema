# T055 — Acceptance walkthrough: every requirement verified

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 051, 054 |
| Unblocks | — |
| Status | `todo` |

**Objective.** A script that proves each of R1–R18 works on device, with a pass/fail per line.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Anti-slop rules and five-dimension review* · *Anti-slop rules and five-dimension review › Design lint: banned by default*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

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
- [ ] Matches `design/index.html` › Anti-slop rules and five-dimension review — same order, same states, tonal separation without borders

## Notes

This is the document that decides whether the project is done. A green build is not acceptance; a book you actually listen to for an hour is.

## Decisions (2026-11-23)

- R2/R6 custom voice is accepted in this release as **import + validate + select
  + fallback**, not as a quality promise. Full custom narration is Experimental
  and deferred until the macOS trainer clears the gate.
- The acceptance line must state the T047 result honestly: 7/10 intelligible on
  a 25-minute corpus, 77 MB model, RTF 0.059. Do not mark “clone a voice” as
  fully satisfied without that caveat.
- Add the hostile cases already listed (custom voice deleted mid-book, model
  deleted mid-book) and verify they fall back without losing the cursor.
- See `docs/07-feature-request.md` FR-05 and FR-08.
