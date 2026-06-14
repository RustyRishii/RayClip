# RayClip Architecture

RayClip is an open-source, end-to-end-encrypted clipboard sync between macOS and
Android. You keep **Gboard** as your default keyboard. Two devices pair with a
**6-digit code** (like connecting YouTube to a TV); after that, clips sync
through a relay server that only ever sees ciphertext.

See `PROTOCOL.md` for the exact wire format and crypto contract.

## Diagram

```mermaid
graph TD
    subgraph Mac["💻 Mac app (Swift, menu bar)"]
        pb[NSPasteboard]
        mc[AES-GCM + local pairing store]
        pb <--> mc
    end

    subgraph Server["☁️ Relay server (Node on Render)"]
        rooms[(Rooms: roomId → ciphertext<br/>in-memory, TTL, no disk)]
        pair[6-digit pairing broker]
    end

    subgraph Android["📱 Android app (Gboard stays default)"]
        acl[Android Clipboard]
        send[Bubble + text-selection<br/>one-tap send]
        recv[Foreground service<br/>SSE receive]
        acl <--> send
        recv --> acl
    end

    mc == "POST encrypted clip / SSE receive" === Server
    send == "POST encrypted clip" === Server
    Server == "SSE encrypted clip" === recv

    zk["Server relays ciphertext only.<br/>Room key is held just during the<br/>2-min pairing window, then forgotten."]
    Server -.-> zk

    classDef mac fill:#e0f2fe,stroke:#0284c7,color:#000;
    classDef server fill:#fef08a,stroke:#ca8a04,color:#000;
    classDef android fill:#dcfce7,stroke:#16a34a,color:#000;
    class Mac mac
    class Server server
    class Android android
```

## Components

### 1. Server (`/server`)
A single-file Node relay. No database, no disk — clips live in memory with a
1-hour TTL.

- **Pairing:** `POST /v1/pair/new` mints a 6-digit code + a room (`roomId`,
  `roomKey`, `roomToken`). `POST /v1/pair/claim` links the second device.
  `GET /v1/pair/status` lets the first device poll for completion. The server
  generates `roomKey`, hands it to both devices during the ≤120 s pairing
  window, then **discards it** — after pairing it can't decrypt anything.
- **Relay:** `POST/GET /v1/rooms/{roomId}/clips` and an SSE stream
  `/v1/rooms/{roomId}/events`, all gated by the per-room `roomToken`.
- **Resilience:** rooms are re-created on first authenticated request after a
  restart (trust-on-first-use of the high-entropy `roomToken`), so a redeploy
  never unpairs anyone.

### 2. Mac app (`/mac-app`)
Native Swift menu-bar app (LSUIElement, macOS 13+).

- **Send:** watches `NSPasteboard` (1 s), AES-GCM encrypts, POSTs to the room.
- **Receive:** holds an SSE stream, decrypts, writes `NSPasteboard`.
- **Pairing UI:** show a QR code or enter a 6-digit code. Credentials live in a local Application Support pairing file with user-only permissions.

### 3. Android app (`/android`)
Standalone app — **Gboard stays your default keyboard**.

- **Receive (automatic):** a foreground service holds the SSE stream and writes
  incoming clips to the clipboard. *Writing* the clipboard is allowed from the
  background.
- **Send (one tap):** *reading* the clipboard in the background is **not**
  allowed on Android 12+ — only the default IME or the currently focused window
  may read it. So sending is triggered by the user:
  - a **floating bubble** (overlay) whose tap launches a 0-pixel focused
    activity that legally reads the clip, encrypts, and POSTs it; or
  - the **text-selection toolbar** ("RayClip" in the Copy/Share popup), which
    receives the selected text directly in the intent — no clipboard read needed.
- Creds live in EncryptedSharedPreferences.

## Why Android send is one tap (not automatic)

Android grants background clipboard **read** to exactly one role we can't claim
without replacing Gboard: the default IME. Everything else — services,
accessibility, overlays — is blocked at the OS level. The one legal opening is
that a **focused window** may read the clipboard, so a single tap (which gives
our activity focus for ~50 ms) is the minimal honest trigger. Receiving is
automatic because background clipboard **write** is permitted.

## Security model

- Clips are AES-256-GCM encrypted on-device with a key only the paired devices
  hold. The server stores/forwards ciphertext and never writes to disk.
- v1 trust assumption: the server generates and briefly holds the room key
  during pairing. A future PAKE handshake can remove even that, with no change
  to the 6-digit UX.
- `sourceDeviceId`/`sourceDeviceName` travel as plaintext metadata (echo
  suppression + "from My Mac" labels); clip text never does.
