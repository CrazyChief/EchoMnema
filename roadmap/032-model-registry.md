# T032 — Model manifest, downloader and checksum

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 031 |
| Unblocks | 033, 040, 051 |
| Status | `todo` |

**Objective.** Models are downloadable, resumable, verified and deletable — R5.

## Files

- Create: `BookReader/Models/ModelManifest.swift`
- Create: `BookReader/Models/ModelRegistry.swift`
- Create: `BookReader/Models/ModelDownloader.swift`
- Create: `BookReader/Resources/models.json`
- Test: `BookReaderTests/ModelDownloaderTests.swift`

## Steps

1. `models.json` entries: `id, kind, displayName, version, url, bytes, sha256, ramClass, license, licenseURL, files[]` — seed with `supertonic-3`, `piper-uk-medium`, `qwen3-1.7b-iq4xs` (964 MB), `qwen3-0.6b` (~400 MB) and `gemma-4-e2b-q4km` (3 269 MB, ramClass 8). Every `bytes` value must be copied from the HF API, and every `ramClass` must be justified by the RAM envelope in `docs/00-analysis.md` §2.3b, not guessed.
2. Download with a `URLSession` download task, resumable (`resumeData`), with progress as `AsyncStream<Double>`.
3. Verify SHA-256 after download; mismatch → delete the folder and throw `.checksumMismatch`.
4. Install to `Application Support/Models/<id>/<version>/`; record an `InstalledModel` row.
5. Delete removes folder + row, with a warning if it is the active model.

## Verification

- [ ] A tampered file (one byte flipped) is rejected and removed
- [ ] Interrupting a download and restarting resumes rather than restarting
- [ ] Deleting the active TTS model makes the next Play request the download flow instead of failing silently

## Notes

Sizes in the manifest must be exact: the download UI and the device-RAM filter both read them, and a wrong `bytes` makes the storage screen lie.
