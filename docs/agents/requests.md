# Agent tooling requests

Requests for scripts or skills that remove repeated mechanical work. Keep each entry structural: what repeats, what replaces it, who picks it up.

- **Simulator tap helper.** Every UI verification re-derives the Simulator window bounds and compiles an ad-hoc `CGEvent` binary to tap device coordinates (`simctl` has no tap). Add `Scripts/sim-tap.sh <x> <y>` that takes device points and posts the click, so tasks verify taps with one command. Owner: tooling; no task depends on it.
- **Frame-bench runner.** Every UI frame check repeats the same build → install → seed the app container → launch with an env benchmark → poll the console for the result line (T017 scroll, T022 typing). Add `Scripts/frame-bench.sh --device <udid> --seed <dir> --env KEY=VALUE` that wraps that loop and prints the meter line. Owner: tooling; no task depends on it.
