# T054 — IPA export and sideloading workflow

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 016, 066 |
| Unblocks | 055 |
| Status | `todo` |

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

- [ ] The app installs on the owner's iPhone from Xcode and launches after trusting the certificate
- [ ] A fresh install after 7 days works by following only the written doc
- [ ] The doc states what breaks when the profile lapses (app will not launch until re-signed)

## Notes

Identity changed on 2026-11-24: the app and its bundle ID are EchoMnema / `com.crazychief.echomnema`, and the old `com.crazychief.bookreader` app must not be described here. The new bundle ID is a separate app ID on the free account; the install doc must say so, because the owner's ten-app-ID budget now has two entries.

Data survives re-signing; the app is only re-provisioned. Do not tell the user to 'reinstall' — that wording implies data loss and it is wrong.
