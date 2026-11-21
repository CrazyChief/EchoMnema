# T039 — Define TranslationEngine and wire the Apple framework

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 031 |
| Unblocks | — |
| Status | `blocked` |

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

- [x] `uk↔en` translates on device with the Apple engine (verify `LanguageAvailability` at runtime; do not assume)
  Physical iPhone 14 (iOS 27.2.1): probe `uk->en installed`, `en->uk installed`; live batch `["Привіт, світе.", "Це перевірка перекладу.", "Ліс мовчить."]` → `["Hello, world.", "This is a translation check.", "The forest is silent."]` in 0.067 s, reverse pair → `["Ліс тихий.", "Привіт, світе."]`. The iOS 26.5 simulator reports the same pair as `unsupported`, which is why the engine probes instead of assuming. Output in [`docs/evidence/039-translation.txt`](../docs/evidence/039-translation.txt).
- [x] Unsupported pair surfaces a specific error the UI can render
  `appleEngineRefusesAnUnsupportedPair` drives the real engine with `zz → en` and asserts `TranslationEngineError.unsupportedPair`, whose `errorDescription` is "This device cannot translate ZZ to EN."
- [ ] No network is required after the system model pair is installed
  **Blocked on a manual step.** The pair reports `.installed`, the engine never calls `prepareTranslation()`, and the translation completes — but the phone still had internet during the run (`T039 network reachable=true`), so this box is not yet proven. Scripted radio-off attempts failed: the throwaway XCUITest runner reports `Timed out while enabling automation mode`, because Developer › Enable UI Automation is off and that toggle itself needs a tap on the device. Run [`docs/evidence/039-translation.txt`](../docs/evidence/039-translation.txt) again with Airplane Mode on to close it.

## Notes

Ukrainian support in the Apple framework must be probed, not assumed — `LanguageAvailability` is the only source of truth and it varies by OS version and device.
