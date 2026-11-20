# T039 — Define TranslationEngine and wire the Apple framework

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 031 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Translation works end to end for plain text with zero downloads, and the protocol supports promptable engines.

## Files

- Create: `BookReader/Translation/TranslationEngine.swift`
- Create: `BookReader/Translation/AppleTranslationEngine.swift`
- Test: `BookReaderTests/TranslationContractTests.swift`

## Steps

1. Protocol exactly as in docs/01-architecture.md §6, including `maxContextSentences` (0 for Apple) and `TranslationContext`.
2. Apple engine: `LanguageAvailability().status(from:to:)` at startup and before each session; batch sentences through one `TranslationSession`; download the pair on first use with a progress handler.
3. If the pair is unsupported, throw `.unsupportedPair` — never silently return the source text.
4. Contract tests with a fake engine: batch order preserved, empty input returns empty, cancellation propagates.

## Verification

- [ ] `uk↔en` translates on device with the Apple engine (verify `LanguageAvailability` at runtime; do not assume)
- [ ] Unsupported pair surfaces a specific error the UI can render
- [ ] No network is required after the system model pair is installed

## Notes

Ukrainian support in the Apple framework must be probed, not assumed — `LanguageAvailability` is the only source of truth and it varies by OS version and device.
