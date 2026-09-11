# RayClip Android (standalone)

A standalone Android app that syncs your clipboard with the RayClip server
while you keep **Gboard as your default keyboard**. No custom IME, no ADB,
no root.

## How it works

Android 12+ only lets an app read the clipboard when it is the **default IME**
or the **currently focused window**. A background app simply cannot read it —
there is no permission, accessibility trick, or service that changes this.

So RayClip splits the two directions:

- **Receiving (Mac → Android)** is automatic. A foreground service holds a
  persistent SSE connection to the server and *writes* incoming clips to the
  clipboard. Writing from the background is allowed.

- **Sending (Android → Mac)** is **one tap**, because reading the clipboard
  needs focus. Two ways to trigger it, both of which briefly run a focused
  activity that legally reads the clip and POSTs it:

  1. **Floating bubble** — a draggable button drawn over other apps. Copy
     something, tap the bubble → "Clipboard sent ✓". Requires the *Display
     over other apps* permission (one normal toggle, not the accessibility
     warning).

  2. **Text-selection toolbar** — select any text → tap **RayClip** in the
     pop-up Copy/Share toolbar. Sends the selected text directly (it arrives
     in the intent, so no clipboard read or permission is even needed).

## Build

```bash
cd android
./gradlew assembleDebug
# -> app/build/outputs/apk/debug/app-debug.apk
```

## PostHog analytics

PostHog analytics is enabled by default when a project token is included in the
build. There is no in-app analytics opt-out. Events contain only coarse product
metadata; RayClip never sends clipboard text, file names, screenshot bytes,
pairing credentials, or raw error messages to PostHog.

Provide the project token at build time instead of committing it:

```bash
POSTHOG_PROJECT_TOKEN=phc_your_project_token \
POSTHOG_HOST=https://us.i.posthog.com \
./gradlew assembleRelease
```

Use `https://eu.i.posthog.com` for an EU PostHog project. The tracked events
cover onboarding, pairing, sync connection, clipboard/file/screenshot outcomes,
and settings changes. PostHog may infer approximate region from the network IP;
review that in the Play Console Data safety form or disable IP geolocation in
your PostHog project if you do not want it.

Each Android install is identified with Rayclip's generated device ID, so it
appears as a PostHog Person profile with app version, Android version, device
manufacturer, and device model properties. Rayclip does not have user accounts,
so it does not send a user's email or real name.

Session Replay is enabled in masked wireframe mode. Text inputs, images, pairing
screens, clipboard history, received-file history, device names, and peer names
are masked; Logcat capture and screenshot-mode replay are disabled. In PostHog,
enable **Record user sessions** in Project Settings before testing. Screenshot
mode can expose sensitive screen content and should only be enabled after adding
and reviewing additional masking.

## Install

Transfer the APK to the phone and tap it (allow "Install unknown apps" for the
file manager / browser), or `adb install app/build/outputs/apk/debug/app-debug.apk`.

## First-run setup

No server URL or token to type — the app knows the server, and you pair with a
6-digit code (like connecting YouTube to a TV).

1. Open **RayClip** and (optionally) set this device's name.
2. Pair with your Mac:
   - On your Mac, open RayClip → **Show a pairing code**, then on the phone tap
     **Enter a code from my Mac** and type it, **or**
   - On the phone tap **Show a pairing code** and type it into the Mac.
3. Once paired, receiving from your Mac is automatic.
4. Toggle **Floating button** → grant *Display over other apps*. The bubble
   appears; drag it anywhere (it snaps to the nearest edge).
5. Tap **Disable battery optimization** so the receive service survives Doze.
6. On Android 13+, allow the notification permission when prompted.

The text-selection **RayClip** toolbar item works the moment the app is
installed — no setup.

Clips are **end-to-end encrypted**: the pairing establishes an AES-256 key held
only by your two devices. The server relays ciphertext and never stores it to
disk.

## Sending text

- **Bubble:** copy → tap the floating button → "Clipboard sent ✓".
- **Toolbar:** select text → tap **RayClip** → "Clipboard sent ✓".
- **Share sheet:** share selected text or a link → choose **Rayclip**.

## Sending screenshots

Under **Screenshot sync** pick a mode:

- **Off** — ignore screenshots.
- **Ask each time** — when you take a screenshot, a notification offers
  "Send to Mac". One tap sends it.
- **Send automatically** — every screenshot syncs silently.

Either mode needs photo/media access (granted on first use). Screenshots arrive
on the Mac **on demand**: they don't overwrite your Mac clipboard automatically —
the Mac shows "Screenshot from <phone> — click to copy", and you click to put it
on the clipboard. Image bytes are end-to-end encrypted just like text; the
server keeps only the latest image briefly and drops it once fetched.

## Permissions used

| Permission | Reason |
|------------|--------|
| `INTERNET` | Talk to the sync server |
| `SYSTEM_ALERT_WINDOW` | Draw the floating bubble (also exempts the bubble tap from background-launch limits) |
| `READ_MEDIA_IMAGES` | Detect new screenshots (only if you enable screenshot sync) |
| `FOREGROUND_SERVICE` + `_SPECIAL_USE` | Keep the receive (SSE) connection alive |
| `POST_NOTIFICATIONS` | Foreground-service + screenshot prompts (Android 13+) |
| `RECEIVE_BOOT_COMPLETED` | Resume receiving after reboot |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | Keep the service alive through Doze |

No accessibility service. No clipboard background-read hacks.

## Files

Share files, photos, videos, links, and plain text from Android's system share
sheet by choosing **Rayclip**. File streams are sent as files; links and text
are sent as encrypted clipboard text.

```
app/src/main/
├── AndroidManifest.xml
├── res/values/{strings,themes}.xml          ← + transparent theme for trampolines
├── res/layout/activity_main.xml
└── java/io/rayclip/android/
    ├── MainActivity.kt                       ← Setup + bubble toggle
    ├── SendClipActivity.kt                   ← Invisible: focus → read clip → send (bubble tap)
    ├── ProcessTextActivity.kt                ← Text-selection "RayClip" toolbar entry
    ├── BubbleOverlay.kt                      ← Draggable floating button
    ├── ClipboardSyncService.kt               ← Foreground: SSE receive + hosts the bubble
    ├── BootReceiver.kt                       ← Auto-start on boot
    ├── api/RayClipApi.kt                     ← HTTP client (POST /v1/clips, GET /v1/clips/latest)
    ├── api/RayClipSseClient.kt               ← Persistent SSE stream for receiving
    ├── settings/RayClipSettings.kt           ← SharedPreferences wrapper
    └── util/RayClipHash.kt                   ← SHA-256
```

## Why not Play Store?

Sideload-only for now. The clipboard model is fully Play-compliant (no
accessibility abuse), but pairing/server setup is manual.

## Notes / caveats

- **Android 12+ "pasted from" toast:** the bubble path reads the clipboard, so
  Android may show a one-line "RayClip pasted from <app>" system toast on each
  send. The **text-selection** path avoids this entirely (it never reads the
  clipboard). Cosmetic only.
- **Background clipboard *write*** (the receive path) is allowed per AOSP, but a
  few OEM skins are stricter. If a Mac→Android clip doesn't land, check that
  battery optimization is disabled for RayClip.
