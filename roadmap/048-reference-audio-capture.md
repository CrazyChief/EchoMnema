# T048 — Capture and normalise reference audio

| | |
|---|---|
| Phase | P6 — Voice cloning |
| Depends on | 047 |
| Unblocks | 049 |
| Status | `todo` |

**Objective.** The user can record or import a 15–30 s reference clip that the cloning engine accepts.

## Files

- Create: `BookReader/Features/Voices/VoiceCaptureView.swift`
- Create: `BookReader/Speech/AudioNormalizer.swift`

## Steps

1. Record via `AVAudioRecorder` (mono) or import a file with `UIDocumentPicker`; show a fixed passage to read, so clips are comparable.
2. Normalise: resample to the engine's rate, mono, trim leading/trailing silence (energy threshold), peak-normalise to −3 dBFS, trim to 30 s.
3. Waveform preview in emerald; "Listen back" secondary button; "Save voice" primary.
4. Show the personal-use notice: cloned voice must be your own; nothing is uploaded.

## Verification

- [ ] A quiet phone recording becomes a clip the engine accepts (level and length within bounds)
- [ ] Rejecting a too-short clip (< 8 s) says why, in words
- [ ] No audio leaves the device (assert: no network request in the capture flow)

## Notes

Bad reference audio is the number one cause of bad cloning output. Trim and normalise here rather than blaming the model later.
