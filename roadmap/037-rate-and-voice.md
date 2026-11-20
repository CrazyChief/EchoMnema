# T037 — Speaking rate and voice selection

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 035 |
| Unblocks | 038, 051 |
| Status | `todo` |

**Objective.** Speed 0.5–2.0× applied at sentence boundaries, and voice selection per book.

## Files

- Modify: `BookReader/Domain/PlaybackCoordinator.swift`
- Create: `BookReader/Features/Player/VoicePickerSheet.swift`

## Steps

1. Rate changes take effect from the next sentence boundary (never mid-buffer) to avoid pitch artefacts and buffer restarts.
2. Voice list grouped by engine, then by language; a language mismatch shows a `FLXBadge` warning.
3. Persist per book in `BookSettings`; global default in `@AppStorage`.
4. Switching voice re-synthesises from the current sentence onward only.

## Verification

- [ ] 0.5× and 2.0× both sound correct and keep the highlight in sync
- [ ] Switching voice mid-chapter does not restart the chapter
- [ ] Picking a Ukrainian voice for an English book shows the mismatch badge

## Notes

Rate changes must also invalidate the audio cache key (rate is part of `hash(text+voice+engine+rate)`), otherwise 2× playback serves 1× buffers.
