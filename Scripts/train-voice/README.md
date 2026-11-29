# Fine-tuning a Piper voice on Apple Silicon

This is the desktop half of T047. It fine-tunes the stock Ukrainian Piper voice
on a single speaker and exports an ONNX voice that the app loads through the
same sherpa-onnx VITS path as `piper-uk-medium`.

Upstream's timings are CUDA-only. The numbers in
[`docs/06-voice-finetune.md`](../../docs/06-voice-finetune.md) were measured on
an M3 Max with PyTorch MPS; nothing here needs a CUDA machine.

## 1. Toolchain

```sh
git clone https://github.com/OHF-Voice/piper1-gpl.git
cd piper1-gpl
python3.12 -m venv .venv
. .venv/bin/activate
pip install --no-cache-dir -e '.[train]'
PATH="$PWD/.venv/bin:$PATH" bash build_monotonic_align.sh
```

`build_monotonic_align.sh` is not optional: the editable install does not build
the Cython alignment kernel, and training fails on the first batch without it.
`espeak-ng`, `ffmpeg` and `cmake` must be on `PATH` (`brew install espeak-ng
ffmpeg cmake`).

## 2. Corpus

- 20–30 minutes of clean, single-speaker Ukrainian.
- 22,050 Hz, mono, 16-bit WAV. This matches the `medium` checkpoint; other
  rates are resampled by the audio loader but keep the cache smaller.
- One line per clip in `metadata.csv`:

  ```text
  utt_0001.wav|speaker_name|Текст цієї фрази.
  ```

  The three-column form is used even for one speaker so the model keeps the
  base checkpoint's speaker embedding count (see step 3).

The T047 run used `kontextox/uk_UA-ASMR` (CC0, 7,318 clips, one speaker) cut to
25.1 minutes / 326 clips. The app's Voice studio archive from T048
(`metadata.csv` + `wav/`) is already in this layout; any Piper CSV works.

Text is fed as characters (`phoneme_type: text`), exactly like
`uk_UA-ukrainian_tts-medium`. Copy the base voice's phoneme map so character ids
line up with the checkpoint's embedding:

```sh
python3 - <<'PY'
import json
config = json.load(open("uk_UA-ukrainian_tts-medium.onnx.json"))
json.dump(config["phoneme_id_map"], open("phonemes.json", "w"), ensure_ascii=False)
PY
```

### Normalise to NFC, not NFD

Upstream's text trainer calls `unicodedata.normalize("NFD", text)`. sherpa-onnx's
character frontend does **not** normalise: it maps the raw UTF-8 codepoints in
`tokens.txt`. For Ukrainian that is a real mismatch — `й` and `ї` are trained as
`и` + combining breve/dieresis while the phone sends the precomposed letters,
whose embedding rows were never fine-tuned. The T047 run reproduced the target
timbre with the stock NFD trainer but the speech was unintelligible.

Patch the text branch before training a voice for sherpa-onnx:

```sh
python3 - <<'PY'
p = "src/piper/train/vits/dataset.py"
s = open(p).read()
s = s.replace('return [list(unicodedata.normalize("NFD", text))]',
              'return [list(unicodedata.normalize("NFC", text))]')
open(p, "w").write(s)
PY
```

The stock Piper CLI still normalises to NFD, so use the app (or the `infer_nfc.py`
style: NFC text, BOS + PAD, char + PAD, EOS) when checking this voice.


## 3. Base checkpoint

Download the matching `medium` checkpoint from
[`rhasspy/piper-checkpoints`](https://huggingface.co/datasets/rhasspy/piper-checkpoints):

```sh
curl -L -o base-uk.ckpt \
  'https://huggingface.co/datasets/rhasspy/piper-checkpoints/resolve/main/uk/uk_UA/ukrainian_tts/medium/epoch%3D2090-step%3D1166778.ckpt'
```

The Ukrainian base was trained with three speakers, so start with
`--model.num_speakers 3` and a one-speaker CSV. The output config then contains
`"num_speakers": 3` and `"speaker_id_map": {"speaker_name": 0}`, and only that
embedding is fine-tuned. Changing it to `1` breaks the warm start.

## 4. Train

```sh
python3 -m piper.train fit \
  --data.voice_name uk_UA-myvoice-ft \
  --data.csv_path corpus/metadata.csv \
  --data.audio_dir corpus/wav \
  --data.cache_dir corpus/cache \
  --data.config_path model/uk_UA-myvoice-ft.onnx.json \
  --data.phoneme_type text \
  --data.phonemes_path phonemes.json \
  --data.espeak_voice uk \
  --data.batch_size 32 \
  --data.validation_split 0.05 \
  --data.num_test_examples 5 \
  --data.length_bucketing true \
  --model.sample_rate 22050 \
  --model.num_speakers 3 \
  --model.warmstart_ckpt base-uk.ckpt \
  --trainer.max_epochs 2000 \
  --trainer.check_val_every_n_epoch 20 \
  --trainer.accelerator mps \
  --trainer.devices 1 \
  --trainer.precision 32 \
  --trainer.num_sanity_val_steps 0 \
  --trainer.default_root_dir run
```

Notes:

- 2,000 epochs is the upstream fine-tune recipe for corpora under ~5 h. On the
  25-minute T047 corpus that is ~206 vocoder passes; 800 epochs (~82 passes)
  underfit and produced unintelligible speech even though the timbre matched.
- `--model.warmstart_ckpt` copies the weights and starts a fresh optimizer and
  LR schedule. `--ckpt_path` instead resumes the base run's epoch counter and
  nearly constant LR, which is not what a new voice wants.
- MPS is forced explicitly. `PYTORCH_ENABLE_MPS_FALLBACK=1` lets the few
  unsupported ops fall back to CPU.
- UTMOS is off in the T047 run (`--model.mos_metric none`) because it downloads
  a predictor and adds a CPU pass per validation. With it off, the stock
  `val_mos` checkpoint callback must be removed, otherwise Lightning aborts on
  the missing metric.
- On a disk under ~10 GB free, change the two `ModelCheckpoint`s in
  `src/piper/train/__main__.py` to `save_weights_only=True` and
  `save_top_k=1`, and drop the `val_mos` callback. Each `medium` checkpoint is
  ~294 MB and the defaults keep eleven of them.

## 5. Export

```sh
python3 -m piper.train.export_onnx \
  --checkpoint run/lightning_logs/version_0/checkpoints/last.ckpt \
  --output-file model/uk_UA-myvoice-ft-medium.onnx
```

The ONNX export carries no frontend metadata. `PiperEngine` appends it on first
load (`frontend=characters`, `sample_rate`, `n_speakers`, `language`,
`comment=piper`, BOS/PAD/EOS ids), which is what makes a `phoneme_type: text`
voice intelligible in sherpa-onnx.

Build `tokens.txt` from the config written during training:

```sh
python3 - <<'PY'
import json
cfg = json.load(open("model/uk_UA-myvoice-ft.onnx.json"))
with open("model/tokens.txt", "w", encoding="utf-8") as f:
    for symbol, ids in cfg["phoneme_id_map"].items():
        f.write(f"{symbol} {ids[0]}\n")
PY
```

Name the config `<onnx-name>.json` beside the model, and keep `tokens.txt` in
the same folder.

## 6. Load on the phone

Copy the folder under the app's model root. The app looks for
`Library/Application Support/Models/<id>/`, where `<id>` is any folder name:

```sh
xcrun devicectl device copy to \
  --device '<your iPhone name>' \
  --domain-type appDataContainer \
  --domain-identifier com.crazychief.echomnema \
  --source model \
  --destination 'Library/Application Support/Models/piper-uk-custom'
```

Then run the T047 gate test:

```sh
xcodebuild test-without-building -scheme EchoMnema \
  -destination 'id=<device-udid>' \
  -only-testing:EchoMnemaTests/PiperEngineTests
```

`fineTunedVoiceLoadsAndNarratesFasterThanRealtime()` prints `T047_RTF` per
sentence and `T047_GATE` with the ONNX size, load time, footprint and worst
RTF. The gate needs `max_rtf < 1.0` and an ONNX at or under 100 MB.
