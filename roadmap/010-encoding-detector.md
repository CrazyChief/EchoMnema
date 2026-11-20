# T010 — Implement encoding detection and override

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009 |
| Unblocks | 011, 012, 013 |
| Status | `done` |

**Objective.** CP1251/CP866/UTF-16 books import without mojibake; the user can override a wrong guess.

## Files

- Create: `BookReader/Ingestion/EncodingDetector.swift`
- Test: `BookReaderTests/EncodingDetectorTests.swift`
- Create fixtures: `BookReaderTests/Fixtures/encoding/{utf8,cp1251,cp866,utf16le}.txt`

## Steps

1. Detection order: BOM → strict UTF-8 decode → CP1251 → CP866 → UTF-16LE → UTF-16BE; return the first that decodes without replacement characters.
2. Expose `static func decode(_ data: Data, override: String.Encoding?) -> (String, String.Encoding)` so the metadata editor can force an encoding (task 018).
3. Tests: each fixture decodes to the expected Ukrainian/English string, and the detected encoding name is asserted.

## Verification

- [x] All four fixtures decode identically for their intended text
- [x] An override of `.windowsCP1251` wins over auto-detection

```text
✔ Test decodesUTF8() passed after 0.001 seconds.
✔ Test decodesCP1251() passed after 0.001 seconds.
✔ Test decodesCP866() passed after 0.001 seconds.
✔ Test decodesUTF16LEWithBOM() passed after 0.001 seconds.
✔ Test overrideWinsOverAutoDetection() passed after 0.001 seconds.
** TEST SUCCEEDED **
```

Full suite: 16 tests, 3 suites, `TEST SUCCEEDED` (iPhone 15, iOS 17.5).

## Notes

CP1251 also decodes CP866 bytes without U+FFFD, so the two single-byte candidates are ranked by non-ASCII plausibility; CP1251 wins ties.

Strict UTF-8 decoding must use `String(data:encoding:)` with a nil check — `String(decoding:as:)` never fails and will happily return U+FFFD garbage for CP1251 input.
