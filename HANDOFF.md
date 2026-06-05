# RayClip — Agent Handoff

A detailed orientation for an agent picking up this project cold. Read this
first, then `architecture.md`, `PROTOCOL.md`, and the per-component READMEs.

---

## 1. What RayClip is

A cross-device, **end-to-end encrypted clipboard + screenshot + (soon) file
sync** between **Android** and **macOS**. Think "Apple Universal Clipboard, but
Android ↔ Mac," delivered through a tiny relay.

- **Repo / open source:** https://github.com/RustyRishii/RayClip (public).
- **Business model:** donation-funded, **NOT SaaS**. This shapes every technical
  decision — server cost must stay near zero.
- **Three components:** Mac app (Dynamic-Island-style "notch"), relay server
  (Node, on Render free tier), Android app (sideloaded APK).

### Hard product constraints (do not violate without asking)
- **Keep server capacity/cost low.** Render **free tier**, **in-memory only** (no
  DB, no disk). Large payloads must NOT be relayed through the server (see file
  sharing plan §11).
- **Server URL is hidden** — baked into the apps via config, not user-entered.
- **Pairing is a 6-digit code** (YouTube-TV style), **NOT QR**.
- **E2E encryption** (AES-256-GCM): the relay must never be able to read
  clipboard/screenshot contents. It only sees opaque ciphertext.
- **Disconnection ≠ unpair.** A peer going offline shows a *presence* status; it
  must NOT drop the pairing. (Explicit user decision.)
- **Normal users:** Android side is sideload-only, Gboard stays the default
  keyboard, and users won't use `adb`. Don't design flows that need developer
  tooling.
- **Commit/push only when the user asks.** The user usually pushes themselves.

---

## 2. Architecture at a glance

```
Android app  <──HTTPS/SSE──>  Relay server (Render)  <──HTTPS/SSE──>  Mac app
   │                              (in-memory, zero-knowledge)               │
   └─ AES-256-GCM ciphertext ───────────────────────────────────────────────┘
        (server brokers the room key during pairing, then forgets it)
```

- **Pairing** creates a "room" via a short-lived 6-digit code. The server
  generates the room key, hands it to both devices, then **forgets it**.
- **Send:** device encrypts → POST to the room → server relays.
- **Receive:** device holds a **Server-Sent Events (SSE)** stream of the room →
  decrypts → applies (writes clipboard / shows screenshot).
- **Images/screenshots** are relayed **on demand**: the sender uploads one
  encrypted image; the server broadcasts a metadata-only SSE event (+ a small
  encrypted thumbnail); the receiver fetches the full bytes lazily.
- **Presence** (is the peer online?) is **heartbeat-driven** — see §6.

---

## 3. Repo layout

```
/server          Node relay. Single file: server/src/server.js (no deps, no DB).
/mac-app         Native macOS app (SwiftUI + AppKit). Hand-rolled swiftc build.
/android         Android app (Kotlin, Gradle).
architecture.md  High-level architecture.
PROTOCOL.md      Wire protocol (endpoints, SSE events, crypto format).
render.yaml      Render deploy config for the server.
HANDOFF.md       This file.
```

---

## 4. The relay server (`server/src/server.js`)

- **Pure Node `http`, no dependencies, no database.** Everything in-memory.
- **State:** `rooms` (Map: roomId → { token, clips[], image, status, sseClients,
  seen, lastPresenceKey, lastActive }) and `pairings` (Map: code → {...}).
- **Restart-safe pairing:** a restart drops in-flight clips (by design) but
  devices stay paired — rooms are **lazily re-created** on the first authenticated
  request (trust-on-first-use of the high-entropy `roomToken`).

### Endpoints (all under `/v1`)
- `POST /pair/new` → `{ code, roomId, roomKey, roomToken, expiresInSec }`
- `POST /pair/claim` (body `{ code, deviceName }`) → room creds + peer name
- `GET  /pair/status?code=` (bearer roomToken) → `{ status, peerDeviceName }`
- `POST /rooms/:id/clips` — upload encrypted text clip
- `GET  /rooms/:id/clips/latest`
- `GET  /rooms/:id/events` — **SSE stream** (the receive channel)
- `POST /rooms/:id/image` / `GET /rooms/:id/image` — on-demand encrypted image
- `POST /rooms/:id/status` / `GET` — phone battery ping (plaintext, non-sensitive)
- `POST /rooms/:id/unpair` — broadcast `unpair` SSE event, drop the room
- `POST /rooms/:id/ping` — **liveness heartbeat** (presence; see §6)

### SSE events emitted
`clip`, `image` (metadata only), `status`, `unpair`. Keep-alive comment every
25s. (There is intentionally **no peer-presence / "disconnected" event** — see §6.)

### Security/limits already in place
- Pairing code brute-force caps (per-IP + global, 60s window).
- `timingSafeEqual` for token checks.
- Body size caps (clip 256 KB, image 8 MB), TTLs (clip 1h, image 5 min, pair
  120s), per-room clip cap (50).
- `Cache-Control: no-store`, `nosniff` on JSON responses.

### Deploy
- Hosted on **Render free tier** → **cold starts (30–60 s)** after ~15 min idle.
  This is the #1 source of weird latency/false-positives; design around it.
- Deploys on **push to `master`** (see `render.yaml`).

---

## 5. Crypto & pairing (`PROTOCOL.md` has the exact format)

- **AES-256-GCM.** Wire format: `base64(nonce(12) ‖ ciphertext ‖ tag(16))`.
- macOS uses **CryptoKit** `AES.GCM` (combined box); Android uses
  **`javax.crypto` `AES/GCM/NoPadding`**. They are interop-tested.
- Room key is 32 random bytes (base64url), generated server-side at pairing and
  delivered to both devices, then forgotten by the server.

---

## 6. Peer presence — REMOVED (deliberately)

There is **no "{peer} disconnected" feature** and there should not be one without
an explicit, well-considered request. It was built, iterated on several times,
and **removed on purpose** because it could not be made reliable on this stack.

**Why it's intractable here:**
- A phone that *abruptly* loses internet never sends a TCP close, and behind
  Render's proxy the socket close can lag by minutes — so socket-state presence
  doesn't work.
- The heartbeat replacement (apps `POST /ping` every 6 s; server ages out silent
  devices) suffered **false positives**: Render free-tier **cold starts** hang all
  heartbeats for 30–60 s, SSE **reconnect races** briefly show a device as alone,
  and Android **Doze** suspends heartbeats entirely when the screen is off for a
  while. Tightening thresholds made false alarms worse; loosening them made real
  detection uselessly slow (~28 s). There was no good middle.
- The false "disconnected" pops were the worst possible UX (anxiety-inducing and
  wrong), so the whole feature was cut.

**What remains:**
- A **static** "Connected to {peer}" line + steady green dot whenever paired (it
  reflects *pairing*, not live reachability).
- The Mac's **own** offline prompt ("Please connect to internet") via
  `NWPathMonitor` — that's the Mac's *own* network, which is reliable, and is a
  different thing from peer presence.
- Graceful degradation: if a peer is offline, a sent clip simply isn't delivered
  live; the peer catches up via the latest-clip fetch on reconnect.

**If you're ever asked to re-add peer presence:** don't reach for heartbeats
again. The only path worth considering is the upcoming **LAN** layer (§11) — on
the same network you can detect the peer directly (mDNS/local socket) without the
relay or Doze problems. Discuss the tradeoffs before building anything.

---

## 7. Mac app (`mac-app/`, SwiftUI + AppKit)

A menu-bar app whose centerpiece is a **Dynamic-Island-style notch** that hangs
from the top center of the screen and **expands on hover or on events**.

### Key files (`mac-app/Sources/`)
- `NotchController.swift` — the brain. `ObservableObject` driving notch state:
  `Tab { home, files, downloads }`, `HomeTab { text, screenshot }`, presence
  (`peerOnline`, debounced), offline state, pinning/banners, `expandedSize`
  (per-tab notch dimensions), link detection (`firstWebURL`, `lastClipURL`).
- `NotchView.swift` — all the SwiftUI for the notch: top bar (Home/Files/Downloads
  tabs · settings · battery), Home (two pills: Text · Screenshot), Files
  (placeholder), Downloads, offline prompt, banners. Custom `NotchShape`,
  `PressableButtonStyle`, `ScreenshotThumb`, `StatusDot`, `DownloadRowView`.
- `NotchShape.swift` — the quad-curve notch silhouette.
- `SyncManager.swift` — pairing, clipboard watch/upload, SSE receive/decrypt,
  on-demand image actions (copy/download/edit/open), heartbeat timer,
  `NWPathMonitor` for internet reachability.
- `RayClipAPI.swift` — typed async HTTP client (incl. `ping`, `unpair`).
- `DownloadsManager.swift` — lists latest 5 from `~/Downloads` behind a
  security-scoped bookmark (explicit TCC grant, not a launch-time prompt).
- `PairStore.swift` / `Keychain.swift` — persisted pairing + device id/name.
- `RayClipCrypto.swift` — AES-GCM (CryptoKit).
- `SettingsView.swift`, `MenuBarPanelView.swift`, `PrivacyView.swift`,
  `AppDelegate.swift`, `RayClipMacApp.swift`, `RayClipConfig.swift`.

### Notch UX notes (hard-won; don't regress)
- The notch shell is **always black** (it impersonates the hardware notch — do
  NOT add a light-mode notch). The Settings window follows system appearance.
- **Top bar must stay pinned** (top-aligned) and the **expanded width must stay
  constant (480)** across tabs — the panel only changes *height*, via
  `expandedSize`. The window itself is a fixed `560×540`; only the *shape* resizes
  inside it, and empty area passes clicks through.
- Offline prompt ("Please connect to internet") shows **only on the Home tab** —
  Downloads/Files are local and stay available offline.
- Home pills and tab buttons use `.contentShape(...)` so the whole control is
  clickable, not just the glyph.
- `Animation.notch` is the shared bouncy spring; `pointingHand()` shows the hand
  cursor on click targets.

### Build
- **Hand-rolled** `mac-app/build.sh` (lists every `.swift` for `swiftc`). New
  source files must be added to `build.sh`.
- ⚠️ **SourceKit per-file diagnostics are false positives** ("Cannot find
  'PairStore'", "no member 'notch'", etc.) because swiftc compiles all files
  together. **The full `./build.sh` is the real check** — it prints
  `Done! ... RayClip.app` on success. Ignore the per-file squiggles.

---

## 8. Android app (`android/`, Kotlin)

A foreground-service app that receives clips, hosts a floating "bubble," and
watches for screenshots. Gboard stays default; sending is done via explicit,
focus-having entry points (you can't read the clipboard from the background).

### Key files (`android/app/src/main/java/io/rayclip/android/`)
- `ClipboardSyncService.kt` — the foreground service: SSE receive → write
  clipboard; bubble host; screenshot watcher; battery report; **presence
  heartbeat** (6 s) + offline debounce; remote-unpair handling + notification.
- `api/RayClipApi.kt` — HTTP client (dedicated executors; generous timeouts for
  Render cold starts; `ping`, `unpair`).
- `api/RayClipSseClient.kt` — SSE client with `onClip/onUnpaired/onPresence`.
- `BubbleOverlay.kt` / `BubbleView.kt` — draggable chat-head overlay
  (SYSTEM_ALERT_WINDOW), animated snap-to-edge, tap-to-send.
- `ScreenshotWatcher.kt` / `ScreenshotNotifier.kt` — observe + send screenshots.
- `SendClipActivity.kt` / `ProcessTextActivity.kt` — focus-having send paths
  (bubble tap; text-selection toolbar).
- `MainActivity.kt`, `OnboardingActivity.kt`, `PermissionsActivity.kt`,
  `BootReceiver.kt`, `settings/` (PairStore, RayClipSettings), `util/` (crypto).

### Sending model
- Clipboard reads require focus → handled in `SendClipActivity` /
  `ProcessTextActivity`, not the background service.
- Screenshots auto-sync via `ScreenshotWatcher` (needs media permission).

### Build
- `cd android && ./gradlew assembleDebug -q` → `app/build/outputs/apk/debug/app-debug.apk`.
- Use **absolute paths** when scripting (cwd can drift between tool calls).

---

## 9. What currently works (shipped)

- 6-digit pairing (show code / enter code), both directions.
- Encrypted text clipboard sync both ways, live over SSE + catch-up fetch.
- Screenshot sync Android → Mac (on-demand image relay + thumbnail). Mac notch
  actions: **Copy** (memory→clipboard, no file), **Download**, **Edit** (saves +
  opens in Preview — interim; built-in annotation editor is future), **Open**
  (tap thumbnail → download + open in Preview, keeps it in the notch).
- Two-pill Home (Text · Screenshot) so a new clip doesn't erase a forgotten
  screenshot.
- **Link detection:** if a received text clip is/contains an http(s) link, an
  **Open** button appears (opens in the default browser). *(Uncommitted as of
  this writing — see §10.)*
- Downloads screen (latest 5 from `~/Downloads`, file-type badges, per-file Send
  button — Send transfer is a STUB, see §11).
- Cross-device unpair (notifies both: Mac notch + Android notification).
- Mac offline prompt (NWPathMonitor, the Mac's *own* network); phone battery in
  the notch. (Peer "disconnected" presence was removed — see §6.)
- Android floating bubble + screenshot auto-send + notification UX.
- Animation pass across both apps (Disney's 12 principles applied where useful).

---

## 10. Current git state (at handoff)

- Branch **`master`**. Latest pushed commit: **`c72aff0` "Disconnected warnings
  fixed + mac UI/UX changes."**
- **Uncommitted (working tree):** `mac-app/Sources/NotchController.swift` and
  `NotchView.swift` — the **link-detection / Open-button** feature (§9). Build is
  green; just needs a commit + push when the user asks.
- Commit convention in this repo: **per-component, "Component: summary"** (e.g.
  `Mac: …`, `Server: …`, `Android: …`). End commit messages with the
  `Co-Authored-By: Claude` trailer.

### Deploy/test caveat (state it every time)
A change spanning server + apps only behaves correctly when **all three are on the
new version**: redeploy the server (push to `master`) AND reinstall **both** the
Mac app and the APK. Half-updated setups (e.g. new server + old app that doesn't
send heartbeats) look *worse*, not better.

---

## 11. Roadmap / pending work

### Next up: File sharing (designed, not built)
Requirements gathered from the user:
- **Mac → Android:** multi-file select (LocalSend-style tick/checkboxes) from the
  Downloads screen; the `sendDownload(_:)` path in `NotchController` is currently
  a **stub**.
- **Android → Mac:** RayClip appears in the Android **share sheet**
  (`SEND`/`SEND_MULTIPLE` intent-filter activity) so a user can share a
  photo/file from WhatsApp/Google Photos/Files to the Mac.
- **Transport (critical for the cost constraint):** **direct LAN** transfer —
  mDNS/Bonjour discovery (`NWListener`/`NWBrowser` on Mac, `NsdManager` on
  Android) + an encrypted TCP socket reusing the pairing key. The **server is NOT
  in the byte path** (relaying MB–GB files would blow the free tier's bandwidth +
  RAM). Hence the product rule **"keep both devices on the same Wi-Fi."**
- **Hotspot works:** if the Mac is on the phone's hotspot, the phone is the
  router and they're on the same subnet — direct transfer needs no internet (only
  local discovery; mDNS or a fallback, since the server can't broker without
  internet).
- **Phase 1 (recommended start):** LAN discovery + a hello handshake between the
  two apps, proven on both Wi-Fi and hotspot, BEFORE building transfer + UI.
- **Edge cases to handle:** not on same Wi-Fi / AP-isolation → graceful "move to
  same Wi-Fi" (don't relay); peer offline → disabled send; file moved/deleted
  since listing; stale Downloads security-scoped bookmark; partial batch
  (per-file success/fail); duplicate filenames on receiver; `content://` URIs
  needing read permission + cache-copy; large video chunking/progress.

### Other parked ideas (named, not started)
- Built-in screenshot **annotation editor** (arrows, blur, censor, crop, lines) —
  replaces the current Preview hand-off in `openImageForEditing`.
- Clipboard **history**; sensitive-content exclusion.
- LAN-first transport for *clipboard* too (relay fallback).
- iOS client; landing page; universal Intel Mac build.
- Bluetooth transport (user floated "BT first, internet fallback").

---

## 12. Gotchas cheat-sheet
- **Render cold start (30–60 s)** is behind most "it's slow / it flapped / pairing
  timed out" reports. Apps already use generous pairing timeouts; presence
  debounce rides it out.
- **SourceKit squiggles in the Mac app are false** — trust `./build.sh`.
- **Don't push to `master` unprompted** (it triggers a deploy). The user pushes.
- **Don't relay large files through the server.** Ever.
- **Notch stays black**; width fixed at 480 expanded; top bar pinned.
- **No peer-presence / "disconnected" feature** — removed on purpose (§6). Don't
  re-add it casually.
- Server has **no persistence** — don't add a DB without revisiting the cost model.
