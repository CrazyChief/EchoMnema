# T049 — Store voice profiles and expose them to TTS

| | |
|---|---|
| Phase | P6 — Voice cloning |
| Depends on | 048 |
| Unblocks | 050 |
| Status | `todo` |

**Objective.** Saved voices appear in the voice picker under "My voices" and can be chosen per book.

## Files

- Create: `BookReader/Features/Voices/VoiceLibraryView.swift`
- Modify: `BookReader/Features/Player/VoicePickerSheet.swift`

## Steps

1. Persist `VoiceProfile` (name, reference path, engine, createdAt); store the WAV under `Application Support/Voices/<id>/reference.wav`.
2. Voice picker groups: "My voices", then preset voices per engine.
3. Delete a profile → deleting its folder; if it is the active voice, fall back to the book's default with a toast.
4. Rename supported; no editing of the audio after save (re-record instead).

## Verification

- [ ] A saved profile survives relaunch and appears in the picker
- [ ] Deleting the active profile falls back cleanly
- [ ] Profiles are listed even when the cloning engine is unavailable, marked "unavailable" rather than hidden

## Notes

Keep the model and the UI decoupled: profiles persist regardless of the gate outcome, so if cloning lands in v2 the user's recordings are still there.
