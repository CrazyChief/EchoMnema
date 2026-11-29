# Third-party notices

EchoMnema's own code is MIT — see [`../LICENSE`](../LICENSE). This file records what else
sits in the repository or arrives on the device, under what terms, and where the full
texts live.

**Rule:** a dependency added to the tree or to `models.json` gets a row here in the same
commit. Recorded 2026-11-27.

## Bundled in this repository

| Component | Location | Licence | Copyright |
|---|---|---|---|
| ONNX Runtime | `Vendor/onnxruntime.xcframework` | MIT | © Microsoft Corporation |
| sherpa-onnx | `Vendor/SherpaOnnxC.xcframework` | Apache-2.0 | © k2-fsa and contributors |
| espeak-ng data | `Vendor/espeak-ng-data` | **GPL-3.0** | © espeak-ng contributors |
| llama.swift 2.10446.0 | Swift package (`mattt/llama.swift`) | MIT | © 2025 Mattt |
| ZIPFoundation 0.9.20 | Swift package (`weichsel/ZIPFoundation`) | MIT | © 2017–2025 Thomas Zoechling |
| ZONOS3-Mini runtime — planned, T070 | `Vendor/`, not yet vendored | MIT | © Zyphra |

Full texts: [`licenses/GPL-3.0.txt`](licenses/GPL-3.0.txt) and
[`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt). MIT components are covered by the
same text as the project's own [`../LICENSE`](../LICENSE), with the copyright lines above.

### espeak-ng — the one that needs reading

espeak-ng is GPL-3.0 and it appears twice: as the data directory `Vendor/espeak-ng-data`
(phoneme tables, dictionaries, voice definitions) and as **compiled code inside
`Vendor/SherpaOnnxC.xcframework`** — the framework exports espeak symbols, so this is not a
data-only dependency.

What that does and does not mean:

- **Publishing this repository** is unaffected. The GPL binds the distributed *binary*, not
  the source tree that references it.
- **Distributing a built app** — TestFlight, App Store, a shared IPA, a paid release —
  attaches GPL-3.0 obligations to that binary, and GPL-3.0 is widely held to be
  incompatible with the App Store's terms.
- **Installing it on your own phone** is not distribution.
- The exact espeak-ng revision inside the prebuilt sherpa-onnx framework is not recorded
  here. Source is available from <https://github.com/espeak-ng/espeak-ng>, and the
  maintainer will provide a matching source archive on request.

Tracked as FI-14 in [`10-future-improvements.md`](10-future-improvements.md).

## Downloaded at runtime — not redistributed here

No model is in this repository. Each is fetched into the app's own container, and each
carries its own licence, which binds the person who uses the weights:

| Model | Licence | Notes |
|---|---|---|
| `supertonic-3` | OpenRAIL-M | Use restrictions travel with the weights |
| `piper-uk-medium` | CC0-1.0 | |
| `piper-en-medium` | MIT | |
| `qwen3-1.7b-iq4xs` | Apache-2.0 | |
| `qwen3-0.6b` | Apache-2.0 | |
| `gemma-4-e2b-q4km` | Gemma Terms of Use | Google's additional use restrictions |
| `zonos3-mini` — planned, T070–T072 | Apache-2.0 weights, MIT runtime | Not yet in the manifest |

`EchoMnema/Resources/models.json` carries a `license` field beside every entry and is the
authoritative in-app record; this table mirrors it.

## Trademarks

MIT covers the code. It grants nothing for the name **EchoMnema**, the logo or the app
icon — those stay with the copyright holder. Fork the code; do not ship a fork under the
same name or mark.
