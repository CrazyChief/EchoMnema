# T049 — Import a trained ONNX voice and expose it to TTS

| | |
|---|---|
| Phase | P6 — Custom voice |
| Depends on | 048 |
| Unblocks | 050 |
| Status | `todo` |

**Objective.** A voice trained on the Mac becomes a selectable narrating voice on the phone, or is rejected with a specific reason.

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

## Notes

Validate on import, not on first play. A voice that appears in the picker and then fails three chapters later is worse than one that never appeared.
