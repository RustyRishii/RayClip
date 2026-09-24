# RayClip protocol & crypto contract

This is the single source of truth the **server**, **Mac app**, and **Android
app** must all agree on. If you change anything here, change all three.

## Components

- **RayClip server** — Node relay on Render. Routes encrypted clips between
  paired devices. Never sees plaintext.
- **RayClip Mac app** — menu-bar app.
- **RayClip Android app** — sideloaded APK.

The server URL is **baked into the apps** (not shown to users). Self-hosters
override it at build time.

## Pairing (6-digit code, YouTube-TV style)

One device "shows a code", the other "enters a code".

1. **Show side** → `POST /v1/pair/new` `{ deviceName }`
   → `{ code, roomId, roomKey, roomToken, expiresInSec }`.
   Display `code`; poll `GET /v1/pair/status?code=…` (Bearer `roomToken`).
2. **Enter side** → `POST /v1/pair/claim` `{ code, deviceName }`
   → `{ roomId, roomKey, roomToken, peerDeviceName }`.
3. Show side's next `pair/status` returns `{ status:"claimed", peerDeviceName }`,
   then the server **deletes the pairing session** (forgets `roomKey`).

Both devices persist `{ roomId, roomKey, roomToken, peerDeviceName }` locally
(Mac: Application Support pairing file with user-only permissions, Android:
EncryptedSharedPreferences with a private-prefs fallback).

Code safety: 120 s TTL · one-time · max 5 bad `status` auth attempts.

### Adding another Mac to an existing pairing

A room may hold more than one Mac (e.g. a work and a personal macOS user on
the same machine, both using the same phone):

1. **Paired Mac** → `POST /v1/rooms/{roomId}/invite` (Bearer `roomToken`)
   `{ roomKey, deviceName, peerDeviceName }` → `{ code, qrValue, expiresInSec }`.
   The server forgot `roomKey` after the original pairing, so the inviting Mac
   hands it back for the ≤120 s invite window (same trust as normal pairing).
   One live invite per room; a new one replaces the old.
2. **Joining Mac** → the normal `POST /v1/pair/claim` → same
   `{ roomId, roomKey, roomToken }`, `peerDeviceName` = the phone's name, and
   `shared: true`.
3. The inviting Mac polls the normal `GET /v1/pair/status` with its `roomToken`.

Both Macs persist `sharedWithOtherMacs: true` in their pairing file.

Rules for Macs sharing a room:

- **Only the macOS user on screen syncs.** On
  `NSWorkspace.sessionDidResignActive` the Mac drops its SSE stream, stops
  battery reports, releases TCP `47857`, stops Bonjour, and withdraws its LAN
  hint (`POST local-peer { deviceId, active:false }`). It resumes on
  `sessionDidBecomeActive`.
- **Macs never sync with each other.** A Mac ignores clips, images, statuses
  and LAN payloads whose `sourceDeviceId` starts with `mac-` (and isn't its
  own), skips `mac-` Bonjour peers, and asks for LAN hints with
  `excludePlatform=mac`.
- `POST /v1/rooms/{roomId}/leave` `{ deviceId, deviceName }` removes only the
  calling device ("Remove this Mac"): the server drops its LAN hint, closes its
  SSE streams and sends peers `event: leave` (`{ left: { deviceId, deviceName } }`,
  informational). `unpair` still tears down the whole room for everyone.

## Clip endpoints (after pairing)

All require `Authorization: Bearer <roomToken>`.

- `POST /v1/rooms/{roomId}/clips` `{ ciphertext, sourceDeviceId, sourceDeviceName }`
- `GET  /v1/rooms/{roomId}/clips/latest` → `{ clip }`
- `GET  /v1/rooms/{roomId}/events` → SSE stream of `event: clip` (text, full),
  `event: image` (image metadata only — see below), `event: status` (battery),
  and `event: unpair` (`{ unpaired: true }` — see below)
- `POST /v1/rooms/{roomId}/unpair` → broadcasts `event: unpair` to the peer, then
  drops the room. Either device calls this when the user unpairs, so the other
  side can clear its pairing and tell the user ("Device unpaired"). An offline
  peer misses the event and learns lazily on its next request.
- `POST /v1/rooms/{roomId}/invite`, `POST /v1/rooms/{roomId}/leave` — see
  "Adding another Mac" above.
- `POST /v1/rooms/{roomId}/local-peer` `{ deviceId, deviceName, platform, port, addresses }`
  publishes a LAN hint (`{ deviceId, active:false }` withdraws it);
  `GET …/local-peer?excludeDeviceId=…&excludePlatform=mac|android` returns the
  freshest matching hint. `platform` falls back to the `mac-`/`android-` id prefix.

Server stores only ciphertext + the two metadata fields, in memory, TTL 1 h.

## Images (on-demand)

Text is pushed eagerly (small). Images are relayed **on demand** to keep server
memory bounded and to avoid silently overwriting the receiver's clipboard:

- `POST /v1/rooms/{roomId}/image` `{ ciphertext, contentType, sourceDeviceId,
sourceDeviceName }` → `{ imageId, deliveredTo }`. The server keeps only the
  **single latest** image per room (short TTL, default 5 min).
- The server then broadcasts an SSE **`event: image`** carrying _metadata_ —
  `{ id, contentType, byteSize, sourceDeviceId, sourceDeviceName, createdAt,
thumbnail }`, **but not the full ciphertext**. `thumbnail` is a small (≤128 KB)
  **encrypted** JPEG preview (same AES-GCM format/key as the clip) so the
  receiver can show a preview without fetching the full image. Receivers do not
  auto-apply the full image.
- `GET /v1/rooms/{roomId}/image` → `{ image: { …meta, ciphertext } }`, fetched
  **only when the user acts on it**. The server **evicts the image after this
  single fetch** (and on TTL).

`contentType` is plaintext metadata (`image/png`, `image/jpeg`, …) so the server
can label/route; the image **bytes stay encrypted** exactly like clip text. The
encryption format below is unchanged — for images the plaintext is the raw image
bytes instead of UTF-8 text.

## Local payloads: files + screenshots + clipboard

Large file bytes, LAN-first screenshot bytes, and LAN-first clipboard bytes are
**not relayed through the server**. Once paired, each app advertises a local TCP
receiver with Bonjour/NSD:

- **Service type:** `_rayclip._tcp`
- **TXT records:** `room`, `device`, `name`, `v`
- A sender may connect only when `room == paired.roomId` and `device != myDeviceId`.
- **Fallback:** both apps also listen on TCP port `47857`; if Bonjour/NSD is
  blocked, the sender scans its local `/24` subnet for that port and then uses
  the same encrypted framed stream.
- Max batch size: **25 files**.
- Clipboard sends are a single `"clipboard"` payload (UTF-8 plaintext bytes
  before encryption, max 256 KiB).
- Screenshots are a single `"screenshot"` payload.

The TCP stream is length-prefixed frames. New builds send file payloads with
**protocol v2**; receivers must continue to accept the old v1 framing so users
can transfer between mixed app versions.

1. Plain JSON header frame:
   `{ protocolVersion, roomId, sourceDeviceId, sourceDeviceName, fileCount, totalBytes, auth, fileResume?, binaryChunks? }`
2. For each payload:
   - encrypted metadata frame: AES-GCM blob of
     `{ name, size, mimeType, kind, transferId?, sentAtMs? }`
   - encrypted chunk frames until `size` plaintext bytes have been received.

Metadata frames remain UTF-8 bytes of the base64
`nonce(12) ‖ ciphertext ‖ tag(16)` AES-GCM blob described below, using the
existing `roomKey`.

Chunk frames are versioned:

- **v1 / `binaryChunks=false` or missing:** chunk frames are UTF-8 bytes of the
  same base64 AES-GCM blob as metadata. This is kept for compatibility with
  older builds.
- **v2 / `binaryChunks=true`:** file chunk frames are raw binary
  `nonce(12) ‖ ciphertext ‖ tag(16)` bytes. This removes the base64 copy/size
  overhead for large files while keeping AES-GCM encryption unchanged.

Receivers accept frames up to **8 MiB**. Mac-to-Android file sends use v2 raw
binary chunks. Android-to-Mac file sends currently use v1-compatible base64
chunk frames with **2 MiB plaintext chunks** so they continue to work with
testers who have not updated the Mac app yet. `kind` is `"file"` by default.
Clipboard payloads use
`"clipboard"`; screenshot payloads use `"screenshot"` so a paired Mac can
surface them in the screenshot notch UI instead of saving them as downloads.
Clipboard/screenshot receivers finish with a small plain ack frame
`{ "ok": true }`; the sender waits for that ack before skipping the server
fallback. The relay server is not in the byte path.

When `fileResume=true` (file sharing path), each file metadata frame is followed
by a plain resume frame `{ "resumeOffset": N }` from the receiver. The sender
continues from byte `N` and, after each file completes, the receiver sends
`{ "ok": true }`. `transferId` identifies the resumable partial on the receiver.

Cancel behavior:

- User-canceled transfers close the active TCP connection immediately.
- The canceling receiver deletes the currently-active partial file.
- A sender cancel stops retries immediately and surfaces `Send canceled`.
- Network interruptions preserve resumable partials so a later retry can resume
  from the receiver's `resumeOffset`.

`auth` is `base64(HMAC-SHA256(roomKey, "rayclip-file-v1\0roomId\0sourceDeviceId\0sourceDeviceName\0fileCount\0totalBytes"))`.
Receivers verify it before surfacing any receive UI, so local file sharing uses
the existing 6-digit pairing secret rather than a separate pairing flow.

## Encryption (the part both apps MUST match byte-for-byte)

- **Algorithm:** AES-256-GCM.
- **Key:** the 32-byte `roomKey`. On the wire `roomKey` is **base64url**
  (`-`/`_`, no padding); decode it to 32 raw bytes before use.
- **Nonce:** 12 fresh random bytes per clip.
- **Tag:** 16 bytes (128-bit), GCM default.
- **Associated data:** none (v1).
- **Plaintext:** the clip text as UTF-8 (text clips), or the raw image bytes
  (image clips). Identical wire format either way.
- **Wire blob (`ciphertext` field):** standard **base64** of
  `nonce(12) ‖ ciphertext ‖ tag(16)`.

This layout is exactly Apple CryptoKit's `AES.GCM.SealedBox.combined`. On
Android, `Cipher("AES/GCM/NoPadding").doFinal()` returns `ciphertext ‖ tag`, so
**prepend the 12-byte nonce yourself** to get the same `nonce ‖ ct ‖ tag`.

Decrypt = base64-decode → split `[0..12)` nonce, `[12..len-16)` ciphertext,
`[len-16..len)` tag → AES-GCM open.

### What is and isn't encrypted

- **Encrypted:** clip text only.
- **Plaintext (visible to server):** `sourceDeviceId` (echo-suppression),
  `sourceDeviceName` (the "from My Mac" label). Acceptable v1 leakage; can be
  folded into the ciphertext later for full zero-knowledge.

## Echo suppression

Each device has a random `deviceId`. Ignore incoming clips whose
`sourceDeviceId == myDeviceId`, and skip re-sending a clip you just received.

## Trust model (v1)

The server generates `roomKey` and holds it only during the ≤120 s pairing
window, then discards it. After pairing it sees only ciphertext. This is
"trust the server briefly during pairing", not full zero-knowledge — a future
PAKE upgrade can remove even that, with no change to the 6-digit UX.
