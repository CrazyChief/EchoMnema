# T032 — Model manifest, downloader, checksum and the model manager screen

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 031 |
| Unblocks | 033, 040, 051 |
| Status | `todo` |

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

- [ ] A tampered file (one byte flipped) is rejected and removed
- [ ] Interrupting a download and restarting resumes rather than restarting
- [ ] Deleting the active TTS model makes the next Play request the download flow instead of failing silently
- [ ] The list hides models whose `ramClass` exceeds the device, and `Show all` explains why they are excluded
- [ ] Deleting the active model forces a replacement choice instead of leaving playback broken
- [ ] Matches `design/index.html` › Product screen blueprints › Model manager — same order, same states, tonal separation without borders

## Notes

Sizes in the manifest must be exact: the download UI and the device-RAM filter both read them, and a wrong `bytes` makes the storage screen lie.
