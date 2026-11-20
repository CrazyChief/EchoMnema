# Agent tooling requests

Requests for scripts or skills that remove repeated mechanical work. Keep each entry structural: what repeats, what replaces it, who picks it up.

- **Simulator tap helper.** Every UI verification re-derives the Simulator window bounds and compiles an ad-hoc `CGEvent` binary to tap device coordinates (`simctl` has no tap). Add `Scripts/sim-tap.sh <x> <y>` that takes device points and posts the click, so tasks verify taps with one command. Owner: tooling; no task depends on it.
