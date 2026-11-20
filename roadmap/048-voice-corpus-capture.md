# T048 — Corpus capture and export for training

| | |
|---|---|
| Phase | P6 — Custom voice |
| Depends on | 047 |
| Unblocks | 049 |
| Status | `todo` |

**Objective.** The user can record a 20–30 minute corpus in the app, resume it across sessions, and export a training-ready archive.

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

## Notes

This is a chore that spans days, so resumability is the feature. A single 30-minute recording session will not happen — design for ten 3-minute ones.
