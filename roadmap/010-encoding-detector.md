# T010 — Implement encoding detection and override

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009 |
| Unblocks | 011, 012, 013 |
| Status | `todo` |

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

- [ ] All four fixtures decode identically for their intended text
- [ ] An override of `.windowsCP1251` wins over auto-detection

## Notes

Strict UTF-8 decoding must use `String(data:encoding:)` with a nil check — `String(decoding:as:)` never fails and will happily return U+FFFD garbage for CP1251 input.
