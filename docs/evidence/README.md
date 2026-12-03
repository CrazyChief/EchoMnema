# Evidence — withheld

The documents in `docs/` cite measurement dumps that lived in this folder. It is **not
published**, so links pointing into it will not resolve. That is deliberate.

**What was here:** 260 files — 150 screenshots, 66 audio samples, 43 logs, one capture
log — about 92 MB, recorded between 20 and 26 November 2026 while the app was built.

**Why it is not published:**

- The screenshots and audio samples were produced from commercial editions, so they
  would republish text the MIT licence does not cover.
- The logs identify the test device by name and model, along with simulator identifiers.
- Many of them use the project's former name, which the public history was rewritten to
  remove.

**What survives:** every number those dumps justified is stated in
[`../07-performance.md`](../07-performance.md), and the tests that assert the behaviour
still run. Nothing required to build or run the app is missing.

**Reproducing a measurement:** the passes live in
[`EchoMnemaTests/PerformancePassDeviceTests.swift`](../../EchoMnemaTests/PerformancePassDeviceTests.swift)
and must run on a physical device — the simulator has no GPU path for the inference
runtimes. You need your own book and about ten minutes per engine.
