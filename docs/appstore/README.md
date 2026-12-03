# App Store material (not yet public-ready)

Everything a submission needs that is safe to publish lives here: fastlane configuration,
screenshots per device class, the privacy manifest (`PrivacyInfo.xcprivacy`), review notes.
None of it is secret, so it belongs in the same repository as the code.

**Two blockers before any submission is possible**, both recorded in
[`../10-future-improvements.md`](../10-future-improvements.md):

- **FI-14 — GPLv3 in the binary.** `SherpaOnnxC.xcframework` exports espeak-ng symbols.
  Sideloading to your own phone is not distribution, so this is harmless today; shipping
  any public binary attaches GPLv3 obligations. A store build has to drop or replace that
  engine path first.
- **FI-18 — two languages.** Narration and translation cover `en` and `uk` only.

Also required and not yet present: an app icon (task 069), a 1024 px master, and a
privacy policy page — trivial in content, since the app collects nothing, but App Review
asks for it regardless.
