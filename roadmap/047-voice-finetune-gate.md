# T047 — GATE (desktop): fine-tune a Piper voice and load it on the device

| | |
|---|---|
| Phase | P6 — Custom voice |
| Depends on | 033 |
| Unblocks | 048 |
| Status | `done` |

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
  **Not met on quality.** It loads and narrates at RTF 0.059, and the timbre is
  recognisably the corpus speaker (ECAPA 0.675 vs 0.080 for stock), but only
  7/10 novel sentences are intelligible at 2,000 epochs. The three failures
  persist from 1,000 through 2,000 epochs, so the limit is the 25-minute corpus,
  not the schedule.
- [x] **Gate missed:** the doc names the failing step (training quality, export, `tokens.txt`, latency) and F14 ships corpus-capture + import only, with preset narration
  Failing step: **training quality**. Export, `tokens.txt`, ONNX metadata,
  load and latency all pass: 77,058,149 B, 0.784 s load, 158,681,072 B footprint,
  mean RTF 0.059 / worst 0.068 on the iPhone 14. F14 ships T048 capture and T049
  import with preset narration; T050's custom-narration half is deferred.
  [`06-voice-finetune.md`](../docs/06-voice-finetune.md) and
  [`evidence/047-voice.txt`](../docs/evidence/047-voice.txt).
- [x] A `medium` fine-tune exports to ≤ 100 MB and loads within the same memory class as the stock Piper voice
  77,058,149 B; loaded `phys_footprint` 158,681,072 B vs 250,021,872 B for the
  stock `uk_UA-ukrainian_tts-medium`, load 0.784 s. Device test:
  `Test run with 8 tests in 1 suite passed ... TEST EXECUTE SUCCEEDED`,
  mean RTF 0.059 / worst 0.068.

## Product decision (2026-11-23)

**Historical gate, not the product path.** The owner rejected Piper's Ukrainian
narration quality after the owner-voice probe (ECAPA 0.756, WER ~0.32) and the
25-minute ASMR gate (7/10). T048–T050 are deferred; no custom voice ships. Keep
this evidence for a future comparison, but do not resume Piper training or ask
for a Piper corpus.

## Notes

Do not attempt zero-shot cloning on device — ZONOS3-Mini needs 2.7 GB minimum (codec 2.1 GB) and 6.6 GB with the cloning encoder, measured from the HF API and rejected by the owner (`docs/00-analysis.md` §2.2b). A fine-tune is the only path that fits, and it is a desktop job.

The gate ran on `kontextox/uk_UA-ASMR` (CC0, one speaker, 25.06 min) because no
owner-voice corpus exists yet. It validates the desktop→device path and sets the
quality bar; it does not prove the owner's timbre. The app-side corpus target
should be **45–60 minutes**, not 20–30: at 25 minutes the 2,000-epoch model
plateaus at 7/10 intelligible sentences. Apple MPS training works (6 h 41 m for
2,000 epochs on 326 clips), unlike upstream's CUDA-only reports. The two
compatibility findings (NFC text, ONNX frontend metadata) are required by T049.
