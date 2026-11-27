# T070 — Build the Zonos3 iOS engine: a reproducible `xcframework`

| | |
|---|---|
| Phase | P12 — EchoMnema narrator (ZONOS3-Mini) |
| Depends on | 001 |
| Unblocks | 071, 072 |
| Status | `deferred` |

**Objective.** Zyphra's ggml runtime builds for iOS from a pinned upstream commit into `Vendor/Zonos3.xcframework` (device arm64 + simulator), its only public surface is a C header, and building the app needs no Rust, Python or network.

## Files

- Create: `Scripts/build-zonos3.sh` — the single entry point: fetch → textnorm → configure → build → package → assert
- Create: `Scripts/zonos3-ios-toolchain.cmake`
- Create: `EchoMnema/Speech/Zonos3/include/zonos3_c.h` — C-only surface, `extern "C"`
- Create: `EchoMnema/Speech/Zonos3/zonos3_c.cpp` — the shim; compiled into the library, not into the app target
- Modify: `.gitignore` — add `.build/`
- Modify: `EchoMnema.xcodeproj/project.pbxproj` — link the framework and `Metal`/`Accelerate`

## Steps

1. Pin `Zyphra/ZONOS3-Mini` at commit `2921b8821772b0bd10a04456863d21abf9d2f283`. Clone the source and its submodules (`servers/ggml/ggml`, `third_party/zyphra-textnorm`) into `.build/zonos3-src`. That directory is gitignored and never committed.
2. Toolchain file: `CMAKE_SYSTEM_NAME=iOS`, `CMAKE_OSX_ARCHITECTURES=arm64`, `CMAKE_OSX_DEPLOYMENT_TARGET=17.0`, `GGML_METAL=ON`, `GGML_ACCELERATE=ON`, CUDA/Vulkan/OpenCL off. Two configurations: `iphoneos` and `iphonesimulator`.
3. Configure through **their** `CMakeLists.txt`. The five patches in `servers/ggml/patches/` (`metal-conv1d-implicit`, `metal-encoder-throughput`, `metal-fusion-exact`, `metal-ncb-env`, `metal-rope-back-template`) are applied at configure time; a hand-listed source build silently drops them, which costs Metal correctness *and* speed.
4. Build only the runtime subset: `src/zonos3-*.cpp`, `zac.cpp`, `spk-encoder.cpp`, `wav.cpp`, and `ggml`. Exclude `server/`, `main.cpp`, `app.cpp`, `pyhost`, `workers`, `edit`, `quantize`/`prune`/`perplexity`, `ssl-encoder`, `zac-encoder`. If CMake cannot exclude them, patch the target list locally and record that patch at the top of the script.
5. Cross-compile `third_party/zyphra-textnorm` for `aarch64-apple-ios` (`cargo build --release --target aarch64-apple-ios`, staticlib) and link it into the slice. Print `rustc --version` and the submodule commit. Skip this and English numerals are not NeMo-normalised — they are read as digit strings.
6. Compile the shim at `-std=c++23` against the app's libc++, so the C++23 surface stays behind the C boundary and the app target keeps `gnu++17`. The header exposes exactly: create/destroy, load (with progress callback), voices, synthesize-into-buffer, cancel, unload, version.
7. Package `Vendor/Zonos3.xcframework` with an `Info.plist`; add it to the app target with `-framework Metal -framework Accelerate` (`-lc++` is already in `OTHER_LDFLAGS`).
8. End the script with assertions, not hopes: both slices exist (`lipo -info`), the documented C symbols are exported (`nm -gU`), no unexpected dynamic dependencies (`otool -L`), and the version string contains the pinned commit.

## Verification

- [ ] `./Scripts/build-zonos3.sh` succeeds from a clean clone on a machine with Xcode 26 and a Rust toolchain, and prints both slice architectures
- [ ] `nm -gU` on each slice lists exactly the C surface documented in `zonos3_c.h` — no more, no less
- [ ] `otool -L` shows no new dynamic dependency beyond Metal / Accelerate / Foundation
- [ ] The app builds for device and simulator; the simulator slice compiles but the engine reports `unavailable` at runtime
- [ ] A device smoke run synthesises one second of audio and prints the real-time factor
- [ ] Shader-compile time and first-audio latency are logged once and written into `docs/evidence/070-zonos3-build.txt`

## Notes

Upstream has **no iOS target** — this script is the only record of how our port is made, so it must be re-runnable, not archaeology. Do not commit `.build/`. If the pinned commit moves, T072's manifest entry must move with it. ggml's Metal backend has no simulator implementation, so numerical confidence comes from the device, and simulator tests cover plumbing only.
