# T036 — Background audio, Now Playing, remote commands

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 035 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Playback continues with the screen locked, and lock-screen / AirPods controls work.

## Files

- Create: `BookReader/Speech/NowPlayingController.swift`
- Modify: `BookReader/App/BookReaderApp.swift`

## Steps

1. `AVAudioSession` `.playback` / `.spokenAudio`, activated on first play; `MPNowPlayingInfoCenter` with title, author, cover, chapter elapsed/duration, playback rate.
2. `MPRemoteCommandCenter`: play, pause, toggle, next/previous **sentence** (not ±15 s).
3. Interruptions: pause on `.began`; resume on `.ended` only when `.shouldResume`. Route change `.oldDeviceUnavailable` → pause.
4. Refresh Now Playing info on every sentence boundary (cheap fields only).

## Verification

- [ ] 10 minutes of locked-screen playback with zero stalls on a physical device
- [ ] AirPods play/pause and double-tap-next move the app's transport
- [ ] Unplugging headphones pauses (does not blast the room)

## Notes

Free-account provisioning does not affect background audio, but it does mean no push and no server — keep everything local, which this design already does.
