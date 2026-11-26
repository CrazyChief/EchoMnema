# T054 — IPA export and sideloading workflow

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 016, 066 |
| Unblocks | 055 |
| Status | `blocked` |

Deliverable complete. **Blocked on:** the owner's 7-day refresh verdict from the
pre-rename build. The calendar-bound profile-expiry check under **Scheduled
owner verification** stays unticked until that verdict; the rest is merged so
T055 can proceed on the written procedure.

**Objective.** The app — **EchoMnema**, bundle `com.crazychief.echomnema` (task 066) — can be installed and refreshed on the owner's iPhone without a paid account, with the procedure written down.

## Files

- Create: `docs/08-install-and-refresh.md`
- Modify: `EchoMnema.xcodeproj` (signing settings)

## Steps

1. Configure signing for a Personal Team: automatic signing, own bundle id, own Apple Account; document the 7-day expiry, 3-app limit and Developer Mode requirement.
2. Write the Xcode-run path (cable, Cmd+R, trust the developer certificate).
3. Write the IPA path: Archive → export with a development profile → install via SideStore; note that SideStore refreshes on-device through a local VPN, while AltStore needs AltServer awake on the same network.
4. Add an in-app About note pointing at the doc.

## Verification

- [x] The app installs on the owner's iPhone from Xcode and launches after trusting the certificate
  `xcodebuild -scheme EchoMnema -configuration Debug -destination
  'platform=iOS,id=3BA5A80F-5831-516B-998A-A655A042E273'` →
  `** BUILD SUCCEEDED **` (exit 0). `codesign -dvv` on the product:
  `Identifier=com.crazychief.echomnema`, `TeamIdentifier=<redacted-team-id>`,
  `Authority=Apple Development: Dmitry Danilov (XPSR28HG89)`.
  `devicectl device install app` → `App installed` for
  `com.crazychief.echomnema`; `devicectl device process launch` →
  `Launched application with com.crazychief.echomnema bundle identifier`;
  `devicectl device info processes` shows PID 4741 running the app. The
  certificate was already trusted from T066, so no “Untrusted Developer” prompt
  appeared.
- [x] The doc states what breaks when the profile lapses (app will not launch until re-signed)
  [`docs/08-install-and-refresh.md`](../docs/08-install-and-refresh.md) §“What
  breaks when the profile lapses”: “iOS will not launch EchoMnema: tapping the
  icon does nothing, or iOS says the developer cannot be verified… Sign the app
  again by any path above and it launches normally.” It also states that
  deleting the app is the wrong fix because it removes the container.

## Scheduled owner verification (not yet due)

- [ ] A fresh install after the profile expires works by following only the written doc
  **Not passed.** The embedded profile reports
  `ExpirationDate = 2027-11-26T15:05:24Z`, so a 7-day lapse cannot be
  exercised today. On 2026-11-26 the re-provisioning path itself was exercised:
  `devicectl install` over the already-installed app, then
  `devicectl process launch`, and the app opened. The doc-only expiry check is
  due at the next profile boundary; run it using only
  [`docs/08-install-and-refresh.md`](../docs/08-install-and-refresh.md), then
  tick this box and record the date. The profile `TeamIdentifier` is
  `<redacted-team-id>` and Xcode reports `isFreeProvisioningTeam = 1`.

## Notes

Identity changed on 2026-11-24: the app and its bundle ID are EchoMnema / `com.crazychief.echomnema`, and the pre-rename bundle ID must not be described here. The new bundle ID is a separate app ID on the free account; the install doc must say so, because the owner's ten-app-ID budget now has two entries.

Data survives re-signing; the app is only re-provisioned. Do not tell the user to 'reinstall' — that wording implies data loss and it is wrong.
