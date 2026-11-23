# Product facts, evidence, scope

Parent: [AGENTS.md](../../AGENTS.md)

## Evidence

- Model sizes are measured, never estimated: `bytes` come from the Hugging Face API. `ramClass` must be justified by the RAM envelope in [`00-analysis.md`](../00-analysis.md) §2.3b. Sources: §7.
- `models.json` schema (T032): `id, kind, displayName, version, url, bytes, sha256, ramClass, license, licenseURL, files[]`.
- Settled decisions ([`README.md`](../../README.md) › Decisions taken, `00-analysis.md` §6): Supertonic 3 primary TTS with Piper fallback; **custom voice deferred 2026-11-23** (Piper quality rejected by the owner; Supertonic 3 cloning/fine-tune unproven); Apple Translation by default, Qwen3-1.7B for promptable translation, one RAM-gated quality tier chosen by T046.
- Changing a settled decision is a manifest edit across `README.md`, `docs/` and the affected tasks — not a local substitution.

## Requirements

- Behaviour is defined in [`02-features.md`](../02-features.md): features F1–F16, requirements R1–R18 with a traceability table at the end.
- That requirement → feature → task mapping is the only source for "is this in scope".

## Platform limits

- iPhone first. `ramClass` is 2/4/6/8 GB; UI gates by `ProcessInfo.physicalMemory` and offers a capability only where it fits.
- Free Apple Account provisioning expires every 7 days; SideStore refreshes on device. Re-signing preserves data — the app is re-provisioned, not reinstalled.

## Out of scope

DRM removal · OCR for scanned PDFs · **custom voice cloning/fine-tuning (deferred 2026-11-23)** · on-device zero-shot voice cloning · sync, accounts, cloud, sharing, analytics, telemetry · App Store/paid-account features (push, TestFlight) · TTS outside the model's 31 languages.

## Doc ownership

`docs/00`–`03` exist. Planned docs are created by their tasks and must not be renumbered:
`05-translation-bakeoff.md` (T046) · `06-voice-finetune.md` (T047) · `07-performance.md` (T053) · `08-install-and-refresh.md` (T054) · `09-acceptance.md` (T055).
