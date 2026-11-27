# T073 — GATE: does Zonos actually sound better here?

| | |
|---|---|
| Phase | P12 — EchoMnema narrator (ZONOS3-Mini) |
| Depends on | 071, 072 |
| Unblocks | 074 |
| Status | `deferred` |

**Objective.** Decide with numbers whether Zonos 3 Mini becomes the default narrator, using our own Ukrainian and English text — not the model card's table — and record the verdict either way.

## Files

- Create: `docs/073-bakeoff.md` — the decision record
- Create: `docs/evidence/073-bakeoff.txt` — raw measurements and the frozen corpus
- Create: `Scripts/bakeoff-wer.sh` — host-side WAV → transcript → WER table

## Steps

1. Freeze a corpus: 20 Ukrainian sentences and 20 English sentences from public-domain or self-authored text, saved verbatim in the evidence file. The same 40 strings go to every engine — no prompt tuning between candidates.
2. Synthesise all 40 with: Zonos (two voices), Supertonic 3, Piper medium (uk + en). Export 24 kHz WAVs from the device, not from the Mac.
3. Measure per engine and per language: real-time factor, first-audio latency, peak resident memory, installed size.
4. Transcribe and score: WER against the source text (sherpa-onnx on device, or `whisper.cpp` on the Mac from the same WAVs). Report per language, not pooled — pooling hides exactly the regression that matters.
5. Blind A/B: the owner listens to shuffled, unlabelled clips per language and ranks them. Record the ranking verbatim, including the case where Zonos loses.
6. Decide. Write one line: `Default narrator: <engine>, decided <date>, on <metrics>`. If Zonos does not beat Supertonic on Ukrainian, the Zonos row stays opt-in, T074 closes as "not pursued", and that outcome is stated in both this document and the roadmap.

## Verification

- [ ] The corpus is frozen in the evidence file before any audio is generated
- [ ] A metrics table exists for all three engines with the same 40 sentences
- [ ] WER is reported per language with the transcription command and model named
- [ ] The blind ranking is recorded, unedited
- [ ] `docs/073-bakeoff.md` contains exactly one explicit default-engine decision
- [ ] If the answer is "no", that is written down and T074 is closed rather than quietly dropped

## Notes

Zyphra's own qualification numbers are noisy and include a speaker-less pathology (one eval prompt renders as an unrelated sentence on every backbone), so their table is a sanity check, not evidence about our text. A tie is a valid outcome: keep the smaller engine and leave Zonos as an option.
