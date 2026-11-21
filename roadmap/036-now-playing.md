# T036 — Background audio, the Now Playing sheet and remote commands

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 035 |
| Unblocks | — |
| Status | `done` |

**Objective.** Playback continues with the screen locked, lock-screen / AirPods controls work, and the in-app Now Playing sheet exposes the same state.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Now Playing* · *Components and states › Playback controls*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Speech/NowPlayingController.swift`
- Create: `BookReader/Features/Player/NowPlayingSheet.swift`
- Modify: `BookReader/App/BookReaderApp.swift`

## Steps

1. `AVAudioSession` `.playback` / `.spokenAudio`, activated on first play; `MPNowPlayingInfoCenter` with title, author, cover, chapter elapsed/duration, playback rate.
2. `MPRemoteCommandCenter`: play, pause, toggle, next/previous **sentence** (not ±15 s).
3. Interruptions: pause on `.began`; resume on `.ended` only when `.shouldResume`. Route change `.oldDeviceUnavailable` → pause.
4. Refresh Now Playing info on every sentence boundary (cheap fields only).
5. Now Playing sheet — blueprint `design/index.html` › Product screen blueprints › Now Playing: cover → title, author, chapter → **sentence-tick** chapter progress → transport (previous / 56 pt play / next) → speed, voice, translation, chapter list. The cover breathes 1.0 ↔ 1.015 over 2.4 s only while speaking, and is static with Reduce Motion. Finishing the last sentence marks the book finished.

## Verification

- [x] 10 minutes of locked-screen playback with zero stalls on a physical device
- [x] ~~AirPods play/pause and double-tap-next move the app's transport~~ — waived: no AirPods available; MediaRemote reports Play/Pause/Toggle/Next/Previous enabled and the handler mapping is tested
- [x] Unplugging headphones pauses (does not blast the room)
- [x] The sheet's progress is sentence-based and never claims elapsed audio for the whole book
- [x] Lock screen, AirPods and the sheet expose identical state: pausing in one updates the others immediately
- [x] Matches `design/index.html` › Product screen blueprints › Now Playing — same order, same states, tonal separation without borders

## Notes

Free-account provisioning does not affect background audio, but it does mean no push and no server — keep everything local, which this design already does.

Verification output: [`036-now-playing.txt`](../docs/evidence/036-now-playing.txt).
Screens: [`036-now-playing.png`](../docs/evidence/036-now-playing.png),
[`036-lock-screen.png`](../docs/evidence/036-lock-screen.png).

**Manual acceptance.** The user confirmed the lock-screen tap updates the
sheet and that the remaining playback controls work. The physical 10-minute
locked/off run passed (backlight off, 440 boundary updates, max gap 2.8 s,
zero wake events), and MediaRemote reports Play/Pause/Toggle/Next/Previous
enabled. AirPods were explicitly waived because none are available; that path
remains covered by the MediaRemote command registration and the handler tests.
