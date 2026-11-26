# 08 — Install and refresh on the owner's iPhone

EchoMnema is installed outside the App Store, signed by a free Apple Account
(Personal Team). This is the whole procedure: first install, the Xcode path,
the IPA path through SideStore or AltStore, and what happens when the profile
expires.

The app on the phone is **EchoMnema**, bundle ID `com.crazychief.echomnema`.
That bundle ID is its own App ID on the free account, separate from the
pre-rename app's. Both stay registered, so the ten-App-ID allowance now holds
two of them.

## Free-account limits

| Limit | What it means here |
|---|---|
| 7-day provisioning profile (free-account rule) | A free Personal Team normally expires seven days after signing. After that iOS refuses to launch the app until it is signed again. |
| 3 apps at once | A free account can have three sideloaded apps installed at the same time. EchoMnema counts as one. Removing another sideloaded app is fine; removing EchoMnema deletes its container. |
| 10 App IDs per 7 days | A new bundle ID, or a deleted one re-created, uses one of the ten. EchoMnema's ID and the pre-rename app's ID are already spent. |
| Developer Mode | Required on iOS 16 and later before any development-signed app can run. Enable it once in Settings, then restart the iPhone. |
| Personal Team | This workflow uses the owner's free Personal Team; no paid team, TestFlight or App Store distribution is involved. |

The project is already set to automatic signing with team `<redacted-team-id>`:
`CODE_SIGN_STYLE = Automatic`, `DEVELOPMENT_TEAM = <redacted-team-id>`,
`CODE_SIGN_IDENTITY = "Apple Development"` in both app configurations, and the
same team on the test target. Nothing needs to be typed into the project again.

The authoritative expiry is the `ExpirationDate` inside the built app's
`embedded.mobileprovision`. A free Personal Team normally issues seven days;
the same refresh steps apply whenever the profile's own date is near.

### Profile observed on 2026-11-26

The build installed on 2026-11-26 carries a profile that expires
**2027-11-26T15:05:24Z**, not seven days later:

```sh
security cms -D -i EchoMnema.app/embedded.mobileprovision \
  | plutil -extract ExpirationDate raw -
# 2027-11-26T15:05:24Z
```

So that build needs no weekly refresh; its date is a year out. Xcode still
reports team `<redacted-team-id>` as `isFreeProvisioningTeam = 1`, so the seven-day
rule above is not what this particular profile received. Always read
`ExpirationDate` and refresh before it rather than assuming seven days.

## One-time setup on the Mac

1. Xcode → Settings → Accounts → add the owner's Apple Account. The free
   Personal Team appears under the account.
2. Open `EchoMnema.xcodeproj`, select the **EchoMnema** target →
   **Signing & Capabilities**. Confirm:
   - **Automatically manage signing** is on.
   - **Team** is the owner's Personal Team (`<redacted-team-id>`).
   - **Bundle Identifier** is `com.crazychief.echomnema`.
   If Xcode offers **Register Device**, accept it; the iPhone must be registered
   with the team before it can run the app.
3. If no signing certificate exists: Xcode → Settings → Accounts → select the
   account → **Manage Certificates…** → **+** → **Apple Development**.

## One-time setup on the iPhone

1. Settings → Privacy & Security → **Developer Mode** → on → restart → confirm.
2. Connect the cable, unlock the phone, and tap **Trust This Computer**.
3. First launch only: Settings → General → VPN & Device Management →
   **Developer App** → the owner's Apple Account → **Trust**. Until this is
   trusted, the app installs but iOS refuses to open it.

## Path A — run from Xcode (cable)

This is the quickest way to install or refresh, and the way to recover when a
refresh path fails.

1. Connect the iPhone by cable and unlock it.
2. In Xcode select the **EchoMnema** scheme and the iPhone as the run
   destination.
3. Press **Cmd+R**. The first build on a new machine can take several minutes.
4. If iOS shows “Untrusted Developer”, trust the certificate as in the one-time
   setup above, then launch the app.
5. Keep the cable connected until the app appears on the Home Screen and
   launches.

The app is re-provisioned in place. Books, reading positions, downloaded models
and the audio cache stay in the app container.

## Path B — IPA through SideStore or AltStore

Use this when the phone is away from the Mac, or when the signature needs
refreshing without a cable.

### Export the IPA

1. Connect the iPhone once and let Xcode register it with the team.
2. Select the **Any iOS Device (arm64)** destination, then **Product → Archive**.
3. In Organizer select the new archive → **Distribute App** → **Development** →
   **Export**. Accept the automatically managed signing; the exported folder
   contains `EchoMnema.ipa`.
4. Keep that `.ipa`; SideStore and AltStore both install it directly.

The export uses a development provisioning profile for the same Personal Team,
so the iPhone must be one of the registered devices.

### Install and refresh with SideStore

SideStore refreshes the signature **on the phone** through a local VPN
(StosVPN) and a pairing file, so no Mac needs to be awake at refresh time.

1. Install SideStore itself once (its own guide covers the pairing file and the
   VPN profile).
2. SideStore → **+** → choose `EchoMnema.ipa` → install.
3. Turn on SideStore's background refresh. It re-signs on its own schedule; for
   a seven-day profile that is every week, and the app keeps its container.
4. If a refresh is missed, open SideStore and refresh manually before launching
   EchoMnema.

### Install and refresh with AltStore

AltStore refreshes through **AltServer**, which must be awake on the same
network as the iPhone.

1. Run AltServer on the Mac and keep it running while refreshing.
2. AltStore → **My Apps** → **+** → choose `EchoMnema.ipa` → install.
3. Put the Mac and the iPhone on the same Wi-Fi. AltStore refreshes over the
   local network while AltServer is running.
4. If AltServer was asleep past the profile expiry, start it, refresh EchoMnema
   in AltStore, then launch the app.

Both stores install over the existing app. The app is re-provisioned, not
replaced: the container and its data are untouched.

## Refreshing before the profile expires

A free Personal Team profile normally expires seven days after signing; the
profile in hand may be longer. Read its `ExpirationDate` and refresh before it.
Refreshing before or after the expiry is the same operation; the only
difference is whether the app opens in between.

- **SideStore:** automatic while the phone is on Wi-Fi with the local VPN
  enabled. Check **My Apps** if a refresh was skipped.
- **AltStore:** automatic only while AltServer is awake on the same network.
- **Xcode:** plug in and press Cmd+R, or use Window → Devices and Simulators →
  install the built app.

After a successful refresh, launch the app once to confirm it opens.

## What breaks when the profile lapses

iOS will not launch EchoMnema: tapping the icon does nothing, or iOS says the
developer cannot be verified. The icon may remain on the Home Screen. Nothing
in the container is lost — books, positions, models and caches are still there.
Sign the app again by any path above and it launches normally.

**Do not delete the app to fix this.** Deleting removes the app container with
the imported books, reading positions, downloaded models and audio cache.
Re-signing in place is the fix.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| “Unable to install … application-identifier entitlement” | Signing team or bundle ID changed. Confirm `com.crazychief.echomnema` and team `<redacted-team-id>`, then Product → Clean Build Folder and run again. |
| “Untrusted Developer” on launch | Trust the developer certificate in Settings → General → VPN & Device Management. |
| “Maximum number of apps” | Three sideloaded apps already installed. Remove an app that is not EchoMnema. |
| App installs but will not open, no trust prompt | The profile lapsed. Re-sign through Xcode, SideStore or AltStore. |
| Xcode cannot see the iPhone | Unlock it, accept **Trust This Computer**, confirm Developer Mode is on, and try another cable or port. |
| AltStore cannot refresh | AltServer is not running or is on another network. Start AltServer on the same Wi-Fi. |
| SideStore cannot refresh | The local VPN is off or the pairing file is missing. Re-enable StosVPN and re-import the pairing file in SideStore. |

## Out of scope

Paid Apple Developer Program signing, TestFlight and App Store distribution are
not part of this workflow. The pre-rename app is not documented here; it is
kept only until the EchoMnema install is verified, and its container is not
read by this bundle ID.
