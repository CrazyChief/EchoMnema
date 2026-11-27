# T072 — Model row, voice pack and notices

| | |
|---|---|
| Phase | P12 — EchoMnema narrator (ZONOS3-Mini) |
| Depends on | 070 |
| Unblocks | 073 |
| Status | `deferred` |

**Objective.** The engine's 1.16 GB is installable, resumable, checksum-verified and removable from the existing storage screen, with Apache-2.0 attribution — and the app never touches the other 29.7 GB of the repository.

## Files

- Modify: `EchoMnema/Resources/models.json` — the `zonos3-mini` row
- Create: `docs/third-party-notices.md` — every bundled component and its licence
- Modify: the existing manifest test in `EchoMnemaTests/` (add the row's invariants)

## Steps

1. Add `zonos3-mini`, kind `tts`, display "Zonos 3 Mini", `version` = `2921b8821772b0bd10a04456863d21abf9d2f283`, `ramClass` 6, `license` `Apache-2.0`, `licenseURL` the HF page.
2. `files[]` — only what synthesis needs: `gguf/backbone-ptq.gguf` (663 150 624 B, sha256 `66fceb6d73a8c30bde80249e4112bb308380ab7f3384fa11c8e4048115e4ceec`), `gguf/zac-keep2.gguf` (452 325 440 B, sha256 `834e5b70b88294afc3c702a478487e0664dcc6b574c16fc6167d72444aabeafd`), `gguf/spk-encoder.gguf`, `gguf/steer.gguf` (optional), and four voice packs (`clip.mp3` + `.codes.npy` + `.embedding.npy` each). Every remaining figure comes from `POST /api/models/Zyphra/ZONOS3-Mini/paths-info/main` at the time you write the row — fetch it, never transcribe it from this task.
3. Choose four default voices, one per language × gender (English female/male, Ukrainian female/male), and say which in the commit message. A voice pack's clip is for the repo's own reference; the app only needs codes and embedding.
4. Do **not** add `gguf/zac.gguf` (2.2 GB full-size decoder), `zac-encoder.gguf` + `ssl-teacher.gguf` (5.58 GB, raw-reference cloning), `backbone-ptq-edit.gguf` or `web/`. They are FI-11 and FI-12, and no acceptance criterion in P12 needs them.
5. `docs/third-party-notices.md`: Zonos runtime MIT, weights Apache-2.0, `zyphra-textnorm` MIT, ggml MIT, onnxruntime MIT, sherpa-onnx Apache-2.0. Add the GPLv3 text for the bundled `Vendor/espeak-ng-data` and a source pointer — that data ships today **with no licence file**, which is a real compliance gap the moment the repo is public.
6. Storage screen must show `1.16 GB` and must not offer the row on a 4 GB device — the `ramClass` gate at `ModelRegistry.swift:107` already does this; verify rather than assume.

## Verification

- [ ] `models.json` totals equal the API tree byte-for-byte, and every `sha256` in the file matches a fresh `paths-info` response
- [ ] A fresh install requests only the listed files — no `zac.gguf`, no encoder pair (check the download log)
- [ ] Interrupt at ~60 % and resume; the final checksum verifies
- [ ] Flip one byte in a staged file and the install refuses with a checksum error
- [ ] Deleting the model frees 1.16 GB and the storage screen agrees
- [ ] A 4 GB-class device shows the row as incompatible instead of offering it
- [ ] `docs/third-party-notices.md` covers every bundled component, and the `espeak-ng-data` GPL text is present

## Notes

The weights are Apache-2.0 per the model card, so redistribution is permitted — unlike Supertonic's OpenRAIL-M. The notice file is the whole obligation; there is no royalty and no field-of-use restriction. `models.json` stays the single source of truth for what is downloadable.
