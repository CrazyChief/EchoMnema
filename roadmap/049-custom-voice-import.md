# T049 — Import a trained ONNX voice and expose it to TTS

| | |
|---|---|
| Phase | P6 — Custom voice |
| Depends on | 048 |
| Unblocks | — |
| Status | `blocked` |

**Objective.** A voice trained on the Mac becomes a selectable narrating voice on the phone, or is rejected with a specific reason.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Voice studio* · *Components and states › Fields and selection controls*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Voices/VoiceLibraryView.swift`
- Create: `BookReader/Speech/CustomVoiceValidator.swift`
- Modify: `BookReader/Features/Player/VoicePickerSheet.swift`
- Modify: `BookReader/Features/Voices/VoiceStudioView.swift`

## Steps

1. Import via `UIDocumentPicker` (`.onnx` + `tokens.txt`, optional `config.json`); copy to `Application Support/Voices/<id>/`.
2. Validate before accepting: load through sherpa-onnx and synthesise one probe sentence. Failure → specific error (`badOnnx`, `tokenMismatch`, `emptyAudio`) and no `CustomVoice` row.
3. Persist `CustomVoice` (name, modelPath, baseVoiceID, trainedOn, notes); voice picker groups "Preset" and "My voices".
4. Delete removes the folder; if it was a book's active voice, fall back to the preset voice with one toast (task 050 owns the fallback path).
5. Rename supported; the model files are never edited in place — re-import instead.

## Verification

- [ ] A fine-tuned ONNX imports and narrates a Ukrainian sentence
- [ ] A corrupt or foreign `.onnx` is rejected with a specific message and never appears in the picker
- [ ] Deleting the active custom voice falls back to the preset voice mid-book without a crash
- [ ] The imported voice survives relaunch and is selectable per book
- [ ] Matches `design/index.html` › Product screen blueprints › Voice studio — same order, same states, tonal separation without borders

## Deferral (2026-11-23)

**Do not implement yet.** The import shape in this task is Piper VITS
(`.onnx` + `tokens.txt`), and that quality path was rejected by the owner.
Supertonic 3 is the primary TTS engine, but its archived public material exposes
preset voice styles, not a cloning or fine-tune format; no import package exists
to validate. A desktop feasibility gate must first establish whether Supertonic 3
can clone or fine-tune at all, and what the trained bundle contains. Until then
this task has no valid fixture.

## Notes

Validate on import, not on first play. A voice that appears in the picker and then fails three chapters later is worse than one that never appeared.

## Decisions (2026-11-23)

- **Priority: implement now.** This is the bridge for every macOS-trained voice,
  independent of the T047 quality miss.
- Use the final T047 voice as the test fixture:
  `uk_UA-asmr-final-medium.onnx`, 77,058,149 B, with NFC `tokens.txt` and config.
- Accept `medium` exports at ≤100 MB. Do not reject a voice for weak quality;
  label it Experimental (T050 / docs/07 FR-05). Reject only load, token or empty
  audio failures.
- The import must survive the existing app metadata patch: `sample_rate`,
  `n_speakers`, `language`, `comment`, BOS/PAD/EOS.
- Larger/higher-quality voices are paired-streaming only, not phone downloads.
- See `docs/07-feature-request.md` FR-02 and FR-05.
