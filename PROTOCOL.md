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

Both devices persist `{ roomId, roomKey, roomToken, peerDeviceName }` securely
(Mac: Keychain, Android: EncryptedSharedPreferences).

Code safety: 120 s TTL · one-time · max 5 bad `status` auth attempts.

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
