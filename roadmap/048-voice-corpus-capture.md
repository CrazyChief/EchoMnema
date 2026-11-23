# T048 — Corpus capture and export for training

| | |
|---|---|
| Phase | P6 — Custom voice |
| Depends on | 047 |
| Unblocks | 049 |
| Status | `todo` |

**Objective.** The user can record a 20–30 minute corpus in the app (45–60 minutes recommended for quality), resume it across sessions, and export a training-ready archive.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Voice studio*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Voices/VoiceStudioView.swift`
- Create: `BookReader/Features/Voices/CorpusRecorder.swift`
- Create: `BookReader/Features/Voices/CorpusExporter.swift`
- Create: `BookReader/Speech/AudioNormalizer.swift`

## Steps

1. Guided fixed passages (public-domain text, Ukrainian + English sets) shown in serif; one passage per take, so re-recording a bad take is local.
2. `AVAudioRecorder` mono, 24 kHz, 16-bit; per-passage file `passage-<n>.wav`; progress persisted (`recordedPassages`, `recordedSeconds`) after each take so a relaunch resumes.
3. Normalise on stop: trim leading/trailing silence (energy threshold), peak-normalise to −3 dBFS, reject < 5 s takes with a plain-language reason.
4. Write `metadata.csv` as `wav|text` lines (UTF-8, no quoting games — reject text containing `|`).
5. Export: ZIP of wavs + `metadata.csv` through `UIActivityViewController` (Files/AirDrop). No network path exists in this flow.
6. Show the personal-use notice: only your own voice may be trained; audio never leaves the device except through the share sheet you invoke.

## Verification

- [ ] Recording 5 minutes, force-quitting and relaunching resumes capture and counts minutes accurately
- [ ] `metadata.csv` line count equals recorded passages, Ukrainian text byte-identical after a round trip
- [ ] Exported ZIP opens on the Mac with Piper's expected layout
- [ ] Zero network requests during capture or export (assert with a proxy or a request-log test)
- [ ] Matches `design/index.html` › Product screen blueprints › Voice studio — same order, same states, tonal separation without borders

## Notes

This is a chore that spans days, so resumability is the feature. A single 30-minute recording session will not happen — design for ten 3-minute ones.

## Decisions (2026-11-23)

- T047 gate missed on training quality: 25 minutes plateaued at 7/10
  intelligible. Raise the real corpus target to **45–60 minutes**; keep the
  task’s 5-minute verification as the implementation test.
- Capture is **conditional**: if the macOS app records the corpus, T048 shrinks
  to corpus import/export or is deferred. Decide before building the UI.
- Add QC before export: same mic/room/distance, 24 kHz mono, peak ≈ −3 dBFS, no
  clipping/noise, single speaker, exact transcript alignment, natural narration
  voice. Reject a noisy corpus with a plain-language reason rather than training
  on it.
- A 5-minute probe export → short fine-tune → listen is the recommended product
  path before a full 45–60 minute corpus.
- See `docs/07-feature-request.md` FR-03.
