# T032 — Model manifest, downloader, checksum and the model manager screen

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 031 |
| Unblocks | 033, 040, 051 |
| Status | `done` |

**Objective.** Models are downloadable, resumable, verified, deletable and browsable in-app — R5.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Model manager* · *Components and states › Progress and loading*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Models/ModelManifest.swift`
- Create: `BookReader/Models/ModelRegistry.swift`
- Create: `BookReader/Models/ModelDownloader.swift`
- Create: `BookReader/Resources/models.json`
- Create: `BookReader/Features/Settings/ModelManagerView.swift`
- Test: `BookReaderTests/ModelDownloaderTests.swift`

## Steps

1. `models.json` entries: `id, kind, displayName, version, url, bytes, sha256, ramClass, license, licenseURL, files[]` — seed with `supertonic-3`, `piper-uk-medium`, `qwen3-1.7b-iq4xs` (964 MB), `qwen3-0.6b` (~400 MB) and `gemma-4-e2b-q4km` (3 269 MB, ramClass 8). Every `bytes` value must be copied from the HF API, and every `ramClass` must be justified by the RAM envelope in `docs/00-analysis.md` §2.3b, not guessed.
2. Download with a `URLSession` download task, resumable (`resumeData`), with progress as `AsyncStream<Double>`.
3. Verify SHA-256 after download; mismatch → delete the folder and throw `.checksumMismatch`.
4. Install to `Application Support/Models/<id>/<version>/`; record an `InstalledModel` row.
5. Delete removes folder + row, with a warning if it is the active model.
6. Model manager screen — blueprint `design/index.html` › Product screen blueprints › Model manager: compatible models first (filtered by `ramClass` against `ProcessInfo.physicalMemory` and install state) → name, kind, bytes, RAM class, installed state → activate / delete → `Show all`. Licence text before download; each row exposes progress, cancel, resume, retry. Deleting the active model requires choosing a replacement.

## Verification

- [x] A tampered file (one byte flipped) is rejected and removed
  `tamperedFileIsRejectedAndRemoved` serves the original payload with its last byte flipped against the manifest SHA-256; the download throws `ModelDownloadError.checksumMismatch("model.bin")` and the staging folder no longer exists. The install row is never written (see also `cancellingDownloadDoesNotInstallPartialFiles`). Test log: [`032-model-manager-tests.txt`](../docs/evidence/032-model-manager-tests.txt).
- [x] Interrupting a download and restarting resumes rather than restarting
  `interruptedDownloadResumesWithRangeRequest` starts a real `URLSession` download from a local HTTP server, cancels after the first progress value, then restarts. The second request carries `Range: bytes=…`, final progress is `1`, and the downloaded file equals the original payload byte for byte. `interruptedDownloadExposesResume` proves the row exposes **Resume** after a cancel.
- [x] Deleting the active TTS model makes the next Play request the download flow instead of failing silently
  `deletingActiveTTSRequiresAReplacementAndPlaybackAsksToDownload` deletes the active TTS model with an uninstalled replacement: the row is gone, `playbackGate(for: .tts)` returns `.needsDownload(replacement)`, and the replacement download starts. `playbackGate` is the seam T033's Play request consumes; it returns `.ready(model)` or `.needsDownload(model)`, never `nil` silence.
- [x] The list hides models whose `ramClass` exceeds the device, and `Show all` explains why they are excluded
  `incompatibleModelsAreHiddenUntilShowAll` builds a 6 GB registry: `gemma-4-e2b-q4km` (`ramClass` 8) is absent from `visibleRows`; after `showsAll = true` it appears with `isCompatible == false`. The simulator reports the host's memory (8 GB class), so the screenshot shows the explanation copy, not a hidden row: [`032-show-all.png`](../docs/evidence/032-show-all.png).
- [x] Deleting the active model forces a replacement choice instead of leaving playback broken
  The delete sheet refuses to delete an active model without a replacement: it lists compatible same-kind candidates and only then calls `ModelRegistry.delete(_:replacingActiveWith:)`. The registry throws `.replacementRequired` for a nil replacement (covered by the test above). Screenshot: [`032-delete-replacement.png`](../docs/evidence/032-delete-replacement.png).
- [x] Matches `design/index.html` › Product screen blueprints › Model manager — same order, same states, tonal separation without borders
  Compatible models first, then installed, then active; narration before translation; name, kind, exact size, RAM class and state; licence sheet before download; linear progress with bytes **and** percentage; cancel/retry/resume states; destructive delete with replacement choice. Flat `muted` cards on charcoal, no strokes or shadows, one emerald fill per sheet. Screenshots: [`032-model-manager.png`](../docs/evidence/032-model-manager.png), [`032-show-all.png`](../docs/evidence/032-show-all.png), [`032-license.png`](../docs/evidence/032-license.png), [`032-download-progress.png`](../docs/evidence/032-download-progress.png), [`032-delete-replacement.png`](../docs/evidence/032-delete-replacement.png). `Scripts/design-lint.sh` → `design-lint: clean`; full suite **143 tests in 25 suites passed**, `TEST SUCCEEDED`.

## Evidence

- Manifest sizes are the Hugging Face API values (`tree?recursive=true`, measured 2026-11-21): Supertonic 3 `401 276 918` B / 17 files, Piper `76 737 665` B / 2 files, Qwen3-1.7B IQ4_XS `1 010 383 424` B, Qwen3-0.6B Q4_K_M `396 705 472` B, Gemma 4 E2B Q4_K_M `3 427 880 384` B. `ramClass` is 6 for the four §2.3b 6 GB models and 8 for Gemma, which §2.3b marks hidden on 6 GB.
- A real UI install of Supertonic 3 produced `InstalledModel(supertonic-3, tts, 3cadd1ee, 401276918, 6)` and `Application Support/Models/supertonic-3/3cadd1ee/` with all 17 files, `401 276 918` bytes and **0** checksum mismatches against the manifest: [`032-model-manager.txt`](../docs/evidence/032-model-manager.txt).
- Partial installs are impossible: `cancellingDownloadDoesNotInstallPartialFiles` cancels mid-transfer and asserts no `InstalledModel` row and no install folder.

## Notes

Sizes in the manifest must be exact: the download UI and the device-RAM filter both read them, and a wrong `bytes` makes the storage screen lie.
