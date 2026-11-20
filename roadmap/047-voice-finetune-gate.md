# T047 — GATE (desktop): fine-tune a Piper voice and load it on the device

| | |
|---|---|
| Phase | P6 — Custom voice |
| Depends on | 033 |
| Unblocks | 048 |
| Status | `todo` |

**Objective.** A hard go/no-go on the only voice path that fits an iPhone: fine-tune a VITS voice on the Mac, load the exported ONNX on the phone.

## Files

- Create: `docs/06-voice-finetune.md`
- Create: `Scripts/train-voice/README.md`

## Steps

1. Timebox: 3 working days. **Desktop work only** — nothing here can block P0–P5, and a failed gate costs the iOS app nothing.
2. Corpus: 20–30 min of clean single-speaker Ukrainian in your own voice. The app's Voice studio export (task 048) or any `wav|text` CSV works.
3. Follow `OHF-Voice/piper1-gpl/docs/TRAINING.md`: fine-tune from the `uk_UA-ukrainian_tts-medium` checkpoint, then export ONNX. A fine-tune may start from any base of the same architecture — it does not have to be the same language.
4. Record the compute actually used (CUDA / Apple MPS / CPU), wall-clock time and memory. Upstream's reported runs are CUDA-only, so Apple Silicon is **UNVERIFIED** until this task runs.
5. Load the exported `.onnx` + `tokens.txt` through the existing sherpa-onnx VITS path (task 033) on device and narrate a Ukrainian sentence.
6. Record in the doc: corpus minutes, training time, hardware, file size, load time, RTF on device, and an honest timbre note (recognisable, not identical).

## Verification

- [ ] **Gate met:** the exported voice loads in the app and narrates Ukrainian with recognisable timbre at RTF < 1.0 on device
- [ ] **Gate missed:** the doc names the failing step (training quality, export, `tokens.txt`, latency) and F14 ships corpus-capture + import only, with preset narration
- [ ] A `medium` fine-tune exports to ≤ 100 MB and loads within the same memory class as the stock Piper voice

## Notes

Do not attempt zero-shot cloning on device — ZONOS3-Mini needs 2.7 GB minimum (codec 2.1 GB) and 6.6 GB with the cloning encoder, measured from the HF API and rejected by the owner (`docs/00-analysis.md` §2.2b). A fine-tune is the only path that fits, and it is a desktop job.
