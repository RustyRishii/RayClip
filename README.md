# RayClip

**Open-source, end-to-end-encrypted clipboard sync between macOS and Android.**
Keep Gboard as your keyboard. Pair with a 6-digit code. Copy on one device,
paste on the other.

RayClip is not a SaaS — it's a project you can self-host, or use against a
community relay kept alive by donations. The relay only ever sees encrypted
bytes; it cannot read your clipboard.

## How it works

Three components:

1. **`server/`** — a tiny Node relay (one file, no database). Brokers 6-digit
   pairing and forwards encrypted clips between paired devices over SSE. Holds
   nothing on disk.
2. **`mac-app/`** — a native Swift menu-bar app. Watches the pasteboard, syncs
   over an encrypted SSE stream.
3. **`android/`** — a standalone app (Gboard stays default). Receives
   automatically in the background; sends with one tap (a floating bubble, or
   "RayClip" in the text-selection menu).

```text
Android  ──encrypted clip──▶  Server (relays ciphertext)  ──SSE──▶  Mac
  ▲                                                                   │
  └──────────────────────────  SSE  ◀──encrypted clip────────────────┘
```

See `architecture.md` for the full design and `PROTOCOL.md` for the wire format
and crypto contract.

## Why a 6-digit code (and one-tap send on Android)

- **Pairing:** like connecting YouTube to a TV — one device shows a code, the
  other types it. No URLs or tokens to copy. The code establishes an AES-256 key
  held only by your two devices.
- **One-tap send on Android:** Android 12+ forbids background apps from *reading*
  the clipboard (only the default IME or the focused window may). Rather than
  hijack your keyboard, RayClip sends on a single tap that briefly gives it
  focus. *Receiving* is fully automatic (background clipboard *write* is allowed).

## Quick start

### 1. Deploy the server

The server is dependency-free Node. Deploy `server/` to Render (a `render.yaml`
blueprint is included) or run it anywhere with `npm start`. It needs no
database and no disk — storage is in-memory by design.

```sh
cd server && npm start   # listens on $PORT (default 8787)
```

Then set the deployed URL in **one place per app**:
- `mac-app/Sources/RayClipConfig.swift` → `serverURL`
- `android/app/src/main/java/io/rayclip/android/RayClipConfig.kt` → `SERVER_URL`

### 2. Build the Mac app (macOS 13+)

```sh
cd mac-app && ./build.sh      # produces RayClip.app
```

Open it → the paperclip menu-bar icon → **Settings** → **Show a pairing code**.

### 3. Build & install the Android app

```sh
cd android && ./gradlew assembleDebug
# install app/build/outputs/apk/debug/app-debug.apk
```

Open it → **Enter a code from my Mac**, type the Mac's code. Done — both say
"Paired". Then enable the floating button for one-tap sending.

## Security

- **End-to-end encrypted** (AES-256-GCM). The relay forwards ciphertext and
  never persists it.
- The server generates the room key and holds it only during the ≤120 s pairing
  window, then forgets it. (A future PAKE upgrade removes even that, keeping the
  6-digit UX.)
- Per-room isolation: every pair gets its own room + token; rooms can't see
  each other.
- Don't sync password-manager fields; clips expire on the server after 1 hour.

## Cost

A single Render Starter instance (~$7/mo, always-on) comfortably serves well
into the thousands of users — the relay is just an encrypted pipe. Self-hosting
is free.

## Status of `heliboard/`

The `heliboard/` folder is the earlier fully-automatic (no-tap) approach: a
HeliBoard fork that syncs invisibly by being the default IME. It's kept as a
reference/fallback; the productized app is `android/` (keeps Gboard).
