# 06 — Custom voice fine-tune gate (T047)

**Final decision (2026-11-23): the Piper custom-voice path is deferred.** The
owner judged Piper's Ukrainian output too low for narration. The owner's
15-minute corpus was split and probed: epoch 300 reached ECAPA 0.756 (voice
match better than T047's 0.675) but Whisper WER ~0.32 — still not usable. No
custom voice ships, no more Piper corpus is requested, and T048–T050 are
blocked. A future Supertonic 3 gate must prove cloning or fine-tuning first.

**Verdict: gate missed on training quality.** The exported voice loads on the
phone, runs at RTF 0.059 and matches the target timbre, but a 25-minute corpus
does not produce reliably intelligible Ukrainian on novel sentences. Export,
`tokens.txt`, metadata and latency all pass; the failing step is the fine-tune
itself. F14 therefore ships corpus capture + import + preset narration, and
custom narration is deferred until a longer corpus and the macOS trainer are
available.

## Measured result

| | |
|---|---|
| Host | MacBook Pro, Apple M3 Max, 16 cores, 64 GB, macOS 26.3.1 |
| Trainer | piper1-gpl `39ac0a04ff01120b1cb7867d21723fa320305b03`, PyTorch 2.15.0, Lightning 2.6.6 |
| Compute | Apple MPS (upstream reports CUDA; this is the Apple Silicon data point) |
| Corpus | `kontextox/uk_UA-ASMR`, CC0, one speaker, 326 clips, **25.06 min**, 22,050 Hz mono, 64 MB |
| Base | `uk_UA-ukrainian_tts-medium` checkpoint, 924,491,400 B, 3 speakers |
| Run | 2,000 epochs, batch 32, 206 vocoder passes, **6 h 41 m 16 s** wall clock |
| Peak RSS | ~2.0 GB observed |
| Validation | best `val_mel` 0.4453 (epoch 1,799), last 0.4557; `val_vocoder_mel` 0.6259 |
| Export | 77,058,149 B ONNX + `tokens.txt` + config |
| Device load | 0.784 s, 158,681,072 B `phys_footprint` after load (stock Piper: 250,021,872 B) |
| Device RTF | mean **0.059**, worst **0.068** over 10 Ukrainian sentences |
| Timbre | ECAPA cosine to corpus **0.671** on device; stock voice 0.080; final-vs-stock 0.076 |
| Intelligibility | **7 / 10** sentences exact or near-correct under `whisper.cpp large-v3-turbo`; 3 novel sentences still mispronounced |

The device figures above are the final 1,799 checkpoint, installed and run on
the iPhone 14.

The device envelope passes every hard limit: the model is 77 MB (limit 100 MB),
loads in 0.7 s, and stays in the same memory class as the stock voice. The
timbre is recognisably the corpus speaker, not identical. The miss is purely
quality: a narrator that replaces “Мій брат живе в Києві вже десять років” with
“Ні працюємо вклювивши тисячі пів” is not shippable.

## The two failures that were fixed

1. **Text normalisation.** Piper's text trainer normalises to NFD; sherpa-onnx's
   character frontend maps the raw NFC codepoints in `tokens.txt`. `й` and `ї`
   were therefore trained as `и`/`і` plus combining marks, while the phone sent
   precomposed letters whose embedding rows were never fine-tuned. The first
   800-epoch run had a strong timbre (ECAPA 0.661) and unintelligible speech.
   Training on NFC fixed the character match and is documented in
   [`Scripts/train-voice/README.md`](../Scripts/train-voice/README.md).
2. **ONNX metadata.** Piper's export has no `sample_rate`, `n_speakers`,
   `language` or `comment`; sherpa aborts on load. `PiperEngine` now appends
   them with the BOS/PAD/EOS entries on first load
   ([`PiperEngine.swift`](../BookReader/Speech/PiperEngine.swift)).

These are compatibility findings for T049, not training-quality findings.

## Why more epochs did not rescue it

The NFC checkpoints were tested at 100, 200, 400, 600, 800, 1,000, 1,500 and
2,000 epochs. Intelligibility rose sharply from 100 to 1,000 (7/10) and then
plateaued; 1,500 and 2,000 stayed at 7/10 with the same three hard sentences.
`val_mel` also plateaus around 0.45. More epochs improved neither the vocabulary
nor the prosody of unseen sentences, which points at the 25-minute corpus, not
the schedule. The 2,000-epoch recipe is still the correct upstream starting
point: 2,000 × 8,192 / 79,660 ≈ 206 passes, above the ~150-pass warning line.
Stopping at 800 left only 82 passes and a partially annealed LR.

The corpus is not the owner's voice. No 20–30 minute owner recording exists yet;
T048 adds capture. This run proves the desktop→device path and sets the quality
bar for the owner's corpus; it does not prove the owner's timbre.

## What F14 ships now

- T048: in-app corpus capture, resume and export (wired for **45–60 minutes**,
  not 20–30, based on this result).
- T049: import and validation of a trained ONNX voice, even before custom
  narration is enabled.
- Preset narration stays the default. T050's custom-narration half is deferred;
  its fallback half still ships.
- The desktop recipe stays in `Scripts/train-voice/README.md` for the macOS
  trainer, where 45–60 minutes, corpus QC and a larger model can be applied.

## Reproduce

The exact commands, corpus layout, NFC patch, export and device install are in
[`Scripts/train-voice/README.md`](../Scripts/train-voice/README.md). Raw numbers
and logs are in [`047-voice.txt`](evidence/047-voice.txt); the device WAVs are
under `docs/evidence/047-voice-audio/`.
