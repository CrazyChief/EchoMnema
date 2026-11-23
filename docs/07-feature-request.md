# 07 — Feature requests

Requests captured from the T047 voice fine-tune gate and the planned macOS
companion app. These are not roadmap contracts yet; a roadmap task is created
when one is scheduled. Date: **2026-11-23**.

## FR-01 — macOS companion app: capture, train, stream

**Request.** A macOS app that pairs with BookReader and owns the expensive voice
work: corpus capture/import, quality checks, fine-tuning, model export, and
streaming narration with larger models. iOS remains the reader, importer and
local fallback.

**Why.** T047 proved iOS inference fits (77 MB ONNX, 158.7 MB loaded, RTF 0.059)
but a 25-minute corpus plateaued at 7/10 intelligible. Bigger models and better
training belong on the Mac; the phone should not train or download 1 GB voices.

**Priority:** high. **Depends on:** T047 result, T049 import.

## FR-02 — Shared voice package contract

**Request.** Define one versioned package for every trained voice:

```text
voice.json        name, base voice, language, corpus minutes, epochs, created,
                  trainer version, SHA-256 of model/tokens/config
model.onnx        medium export for iOS (≤100 MB)
tokens.txt        generated from phoneme_id_map
config.json       phoneme_id_map, num_speakers, speaker_id_map, phoneme_type
```

Rules:

- Text models must train on **NFC**, because sherpa’s character frontend maps
  raw codepoints. NFD training produced good timbre and unintelligible speech.
- ONNX must carry or be patched with `frontend`, `sample_rate`, `n_speakers`,
  `language`, `comment`, BOS/PAD/EOS before sherpa loads it.
- iOS accepts `medium` at ≤100 MB; larger voices are for paired streaming, not
  phone download.
- Import validates by loading and synthesising one probe sentence.

**Priority:** high. **Blocks:** reliable T049 interop and third-party voices.

## FR-03 — Corpus capture and quality gate: 45–60 minutes — DEFERRED 2026-11-23

**Deferred.** Piper quality was rejected by the owner. Do not request more
corpus until a Supertonic 3 gate defines a corpus and training format.

**Request.** Raise the corpus target from 20–30 to **45–60 minutes**, in 3–4
sessions, and add capture QC:

- same mic, room and distance across sessions;
- 24 kHz mono, peak ≈ −3 dBFS, no clipping, no noise/music;
- single speaker, Ukrainian only, natural narration voice (no whisper/ASMR);
- exact transcript alignment; reject `|` in text;
- 5-minute probe → short fine-tune → listen before committing the full corpus.

**Decision needed:** does the macOS app own capture, or does T048 keep phone
capture? If macOS owns it, T048 is reduced to corpus import/export or deferred.
If phone capture stays, T048 keeps its resumable UI but the target becomes
45–60 minutes.

**Priority:** high. **Related:** T048, F14.

## FR-04 — Training job queue and exact pause/resume — DEFERRED 2026-11-23

**Deferred** with the Piper trainer.

**Request.** The macOS trainer needs:

- a job queue (one training per Mac, cloud workers for parallel users);
- checkpoints with model **and** optimizer/LR/RNG state, written atomically;
- pause/resume across days and app relaunches;
- per-job progress, ETA, peak memory and failure reason.

T047’s checkpoints were weights-only for disk reasons, so a resume was a warm
restart, not exact. A product fine-tune must resume exactly.

**Priority:** high for macOS.

## FR-05 — iOS custom voice: import now, narration experimental — DEFERRED 2026-11-23

**Deferred.** T049/T050 are blocked; do not ship a Piper ONNX import.

**Request.** Ship T049 import/validation and the T050 fallback now. Full custom
narration sits behind an **Experimental** label, default off, until the macOS
trainer clears the quality gate.

- Imported voice is selectable per book, survives relaunch, validates on import.
- Missing/corrupt/OOM voice falls back to preset with one toast, same sentence.
- A 7/10 voice is not the default narrator; it may be a personal experiment.

**Priority:** medium. **Depends on:** T049, T050.

## FR-06 — Paired streaming for larger models

**Request.** When the Mac is paired, stream narration from the Mac’s larger
model; when not, fall back to the on-device Piper voice or preset. Do not push
1 GB models onto the phone.

Requirements: bounded buffer, gapless sentence transitions, cancel on pause,
same sentence cursor, no network upload of the corpus.

**Priority:** medium. **Depends on:** macOS app, playback transport.

## FR-07 — Third-party fine-tune: consent, privacy, deletion

**Request.** Any person may fine-tune their own voice, but:

- own voice only; explicit consent recorded with the corpus;
- corpus and model stay local unless the user exports them;
- one-tap delete removes corpus, model, cache and derived data;
- no sharing/gallery of voices in this release;
- clear notice that a 20–30 minute corpus is not studio cloning.

**Priority:** high (legal/ethical).

## FR-08 — Voice quality acceptance

**Request.** Define a release gate for a custom voice:

- automated: ASR word accuracy on a fixed 10–20 sentence set, speaker similarity
  (ECAPA), RTF and memory on the oldest device;
- human: blind listening by a native speaker;
- suggested bar: **≥9/10 intelligible** for default narration; 7/10 may ship as
  Experimental only.

T047’s 1,799 model is the reference: 7/10, ECAPA 0.671, RTF 0.059.

**Priority:** high before custom narration becomes default.

## Open decisions

1. Does the macOS app own corpus capture, or does T048 keep phone capture?
2. Is a 7/10 voice acceptable as Experimental, or must it stay hidden until 9/10?
3. Which model families does the macOS app train — Piper `medium` only, or also a
   larger voice for streaming?
4. Where does the training queue live: local Mac only, or a cloud worker for
   third-party users?
