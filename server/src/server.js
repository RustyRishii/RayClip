import http from "node:http";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

loadEnv();

const host = process.env.RAYCLIP_HOST || "0.0.0.0";
const port = Number(process.env.PORT || process.env.RAYCLIP_PORT || 8787);
const maxClipBytes = Number(process.env.RAYCLIP_MAX_CLIP_BYTES || 262144);
// Images are relayed on-demand: one latest image per room, short TTL, evicted
// on fetch. The body limit allows ~5–6 MB of image after base64 expansion.
const maxImageBytes = Number(process.env.RAYCLIP_MAX_IMAGE_BYTES || 8388608);
const imageTtlMs = Number(process.env.RAYCLIP_IMAGE_TTL_SECONDS || 300) * 1000;
const clipTtlMs = Number(process.env.RAYCLIP_CLIP_TTL_SECONDS || 3600) * 1000;
const pairTtlMs = Number(process.env.RAYCLIP_PAIR_TTL_SECONDS || 120) * 1000;
const localPeerTtlMs =
  Number(process.env.RAYCLIP_LOCAL_PEER_TTL_SECONDS || 90) * 1000;
const roomIdleMs =
  Number(process.env.RAYCLIP_ROOM_IDLE_SECONDS || 30 * 24 * 3600) * 1000;
const maxClipsPerRoom = Number(process.env.RAYCLIP_MAX_CLIPS_PER_ROOM || 50);
const maxPairAttempts = 5;

// Brute-force protection for the 6-digit pairing code. A failed /pair/claim is
// a code guess; without caps an attacker could grind the 1e6 keyspace inside a
// code's 120s lifetime to claim a victim's pairing and obtain its room key.
const claimWindowMs = 60_000;
const claimMaxPerIp = 10; // best-effort (X-Forwarded-For is spoofable)
const claimMaxGlobal = 300; // hard backstop across all clients per window

/**
 * RayClip relay server.
 *
 * Devices pair into a "room" via a short-lived 6-digit code. Within a room the
 * server only relays opaque, client-encrypted clip blobs — it generates the
 * room key during pairing, hands it to both devices, then forgets it. After
 * pairing the server holds only: roomId, roomToken (for auth), and recent
 * ciphertext (in memory, TTL). It cannot read clipboard contents.
 *
 * Everything is in-memory: no database, no disk. A restart drops in-flight
 * clips (transient by design) but devices stay paired — rooms are lazily
 * re-created on the first authenticated request (trust-on-first-use of the
 * high-entropy roomToken).
 */

// roomId -> { token, clips: [], image: null, sseClients: Set, lastActive }
const rooms = new Map();
// code -> { roomId, roomKey, token, displayDeviceName, peerDeviceName, status, createdAt, attempts }
const pairings = new Map();
// ip -> { count, resetAt } failed-claim counters; plus a global backstop.
const claimFailures = new Map();
let globalClaim = { count: 0, resetAt: 0 };

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(
      req.url || "/",
      `http://${req.headers.host || "localhost"}`,
    );
    const method = req.method || "GET";
    const pathname = url.pathname;

    if (method === "GET" && pathname === "/health") {
      // Keep this minimal — don't leak usage counts to anonymous callers.
      return sendJson(res, 200, { ok: true });
    }

    // ---- pairing ----
    if (method === "POST" && pathname === "/v1/pair/new") {
      return handlePairNew(req, res);
    }
    if (method === "POST" && pathname === "/v1/pair/claim") {
      return handlePairClaim(req, res);
    }
    if (method === "GET" && pathname === "/v1/pair/status") {
      return handlePairStatus(req, res, url);
    }

    // ---- room-scoped clip endpoints ----
    const roomMatch = pathname.match(
      /^\/v1\/rooms\/([A-Za-z0-9_-]{16,64})\/(clips|clips\/latest|events|image|status|local-peer|unpair|invite|leave)$/,
    );
    if (roomMatch) {
      const roomId = roomMatch[1];
      const sub = roomMatch[2];
      const room = authorizeRoom(req, res, roomId);
      if (!room) return; // response already sent

      if (method === "POST" && sub === "clips")
        return handleCreateClip(req, res, room);
      if (method === "GET" && sub === "clips/latest")
        return sendJson(res, 200, { clip: latestClip(room) });
      if (method === "GET" && sub === "events")
        return handleEvents(req, res, room);
      if (method === "POST" && sub === "image")
        return handleCreateImage(req, res, room);
      if (method === "GET" && sub === "image") return handleGetImage(res, room);
      if (method === "POST" && sub === "status")
        return handleSetStatus(req, res, room);
      if (method === "GET" && sub === "status")
        return sendJson(res, 200, { status: room.status || null });
      if (method === "POST" && sub === "local-peer")
        return handleSetLocalPeer(req, res, room);
      if (method === "GET" && sub === "local-peer")
        return handleGetLocalPeer(res, room, url);
      if (method === "POST" && sub === "unpair")
        return handleUnpair(res, room, roomId);
      if (method === "POST" && sub === "invite")
        return handleInvite(req, res, room, roomId);
      if (method === "POST" && sub === "leave")
        return handleLeave(req, res, room);
      return sendJson(res, 405, { error: "method_not_allowed" });
    }

    sendJson(res, 404, { error: "not_found" });
  } catch (error) {
    console.error("[rayclip] request failed", error);
    sendJson(res, 500, { error: "internal_error" });
  }
});

server.listen(port, host, () => {
  console.log(`[rayclip] server listening at http://${host}:${port}`);
});

setInterval(pruneExpired, 30_000).unref();

// ---------------- pairing ----------------

async function handlePairNew(req, res) {
  const body = await readJson(req, res);
  if (body === undefined) return;

  const displayDeviceName = sanitizeName(body.deviceName) || "A device";

  const code = generateUniqueCode();
  const roomId = base64url(crypto.randomBytes(24));
  const roomKey = base64url(crypto.randomBytes(32)); // AES-256 key, handed to both devices
  const token = base64url(crypto.randomBytes(32)); // room auth token

  pairings.set(code, {
    roomId,
    roomKey,
    token,
    displayDeviceName,
    peerDeviceName: "",
    status: "waiting",
    createdAt: Date.now(),
    attempts: 0,
  });

  // Create the room now so the display device can subscribe immediately.
  ensureRoom(roomId, token);

  sendJson(res, 200, {
    code,
    qrValue: buildPairQrValue(code),
    roomId,
    roomKey,
    roomToken: token,
    expiresInSec: Math.floor(pairTtlMs / 1000),
  });
}

async function handlePairClaim(req, res) {
  const ip = clientIp(req);
  if (claimThrottled(ip)) {
    return sendJson(res, 429, { error: "too_many_attempts" });
  }

  const body = await readJson(req, res);
  if (body === undefined) return;

  const code = String(body.code || "").trim();
  const peerDeviceName = sanitizeName(body.deviceName) || "A device";

  const pairing = pairings.get(code);
  if (!pairing || Date.now() - pairing.createdAt > pairTtlMs) {
    recordClaimFailure(ip);
    return sendJson(res, 404, { error: "invalid_or_expired_code" });
  }
  if (pairing.status === "claimed") {
    recordClaimFailure(ip);
    return sendJson(res, 409, { error: "already_claimed" });
  }

  pairing.status = "claimed";
  pairing.peerDeviceName = peerDeviceName;
  ensureRoom(pairing.roomId, pairing.token);

  sendJson(res, 200, {
    roomId: pairing.roomId,
    roomKey: pairing.roomKey,
    roomToken: pairing.token,
    // For an invite ("add another Mac"), the joiner's peer is the room's
    // phone, not the Mac that displayed the code.
    peerDeviceName: pairing.claimPeerDeviceName || pairing.displayDeviceName,
    ...(pairing.invite ? { shared: true } : {}),
  });
}

function handlePairStatus(req, res, url) {
  const code = String(url.searchParams.get("code") || "").trim();
  const pairing = pairings.get(code);
  if (!pairing || Date.now() - pairing.createdAt > pairTtlMs) {
    return sendJson(res, 404, { error: "invalid_or_expired_code" });
  }
  // Only the display device (which holds the roomToken) may poll status.
  if (!bearerEquals(req, pairing.token)) {
    pairing.attempts += 1;
    if (pairing.attempts >= maxPairAttempts) pairings.delete(code);
    return sendJson(res, 401, { error: "unauthorized" });
  }

  if (pairing.status === "claimed") {
    // Pairing done — the server no longer needs the key material. Forget it.
    const peerDeviceName = pairing.peerDeviceName;
    pairings.delete(code);
    return sendJson(res, 200, { status: "claimed", peerDeviceName });
  }
  return sendJson(res, 200, { status: "waiting" });
}

// ---------------- clips ----------------

async function handleCreateClip(req, res, room) {
  const body = await readJson(req, res, maxClipBytes);
  if (body === undefined) return;

  const ciphertext = typeof body.ciphertext === "string" ? body.ciphertext : "";
  const sourceDeviceId = sanitizeId(body.sourceDeviceId);
  const sourceDeviceName = sanitizeName(body.sourceDeviceName);

  if (!ciphertext) return sendJson(res, 400, { error: "empty_ciphertext" });
  if (!sourceDeviceId)
    return sendJson(res, 400, { error: "missing_source_device_id" });

  const clip = {
    id: crypto.randomUUID(),
    ciphertext,
    sourceDeviceId,
    sourceDeviceName,
    createdAt: Date.now(),
  };

  room.clips.push(clip);
  while (room.clips.length > maxClipsPerRoom) room.clips.shift();
  room.lastActive = Date.now();
  broadcast(room, clip);

  // How many *other* devices are connected right now (will receive this live).
  let deliveredTo = 0;
  for (const c of room.sseClients) {
    if (c.deviceId && c.deviceId !== sourceDeviceId) deliveredTo += 1;
  }

  sendJson(res, 201, { clip: publicClip(clip), deliveredTo });
}

function latestClip(room) {
  pruneRoomClips(room);
  const clip = room.clips.at(-1);
  return clip ? publicClip(clip) : null;
}

// ---------------- images (on-demand) ----------------
//
// Images are NOT pushed like text. The sender uploads one (encrypted) image;
// the server keeps only the single latest per room, broadcasts a metadata-only
// "image" SSE event (no ciphertext), and serves the bytes once, on demand, via
// GET .../image — evicting them after delivery. This keeps large blobs in
// memory only for the brief window between upload and the peer fetching them.

async function handleCreateImage(req, res, room) {
  const body = await readJson(req, res, maxImageBytes);
  if (body === undefined) return;

  const ciphertext = typeof body.ciphertext === "string" ? body.ciphertext : "";
  const contentType = sanitizeContentType(body.contentType) || "image/png";
  const sourceDeviceId = sanitizeId(body.sourceDeviceId);
  const sourceDeviceName = sanitizeName(body.sourceDeviceName);
  // Optional small encrypted thumbnail, relayed opaquely (a few KB). Capped so
  // it can't be abused to push a large payload through the notification.
  const thumbnail =
    typeof body.thumbnail === "string" && body.thumbnail.length <= 131072
      ? body.thumbnail
      : "";

  if (!ciphertext) return sendJson(res, 400, { error: "empty_ciphertext" });
  if (!sourceDeviceId)
    return sendJson(res, 400, { error: "missing_source_device_id" });

  const image = {
    id: crypto.randomUUID(),
    ciphertext,
    thumbnail,
    contentType,
    byteSize: ciphertext.length,
    sourceDeviceId,
    sourceDeviceName,
    createdAt: Date.now(),
  };

  room.image = image; // single latest image; replaces any previous
  room.lastActive = Date.now();
  broadcastImage(room, image);

  let deliveredTo = 0;
  for (const c of room.sseClients) {
    if (c.deviceId && c.deviceId !== sourceDeviceId) deliveredTo += 1;
  }

  sendJson(res, 201, { imageId: image.id, deliveredTo });
}

function handleGetImage(res, room) {
  const image = room.image;
  if (!image || Date.now() - image.createdAt > imageTtlMs) {
    room.image = null;
    return sendJson(res, 404, { error: "no_image" });
  }
  // Don't evict on fetch: the receiver may both Copy and Download the same
  // image (two fetches). Memory stays bounded — one image per room, dropped by
  // TTL or replaced by the next screenshot.
  sendJson(res, 200, {
    image: { ...imageMeta(image), ciphertext: image.ciphertext },
  });
}

// ---------------- device status (battery) ----------------
//
// A tiny battery ping the phone sends so the Mac notch can show the
// phone's charge. Plaintext metadata (like sourceDeviceName) — non-sensitive,
// not the clipboard content. Latest-only per room; relayed live over SSE.

async function handleSetStatus(req, res, room) {
  const body = await readJson(req, res);
  if (body === undefined) return;

  const hasBattery = Number.isFinite(body.battery);
  const battery = hasBattery
    ? Math.max(0, Math.min(100, Math.round(body.battery)))
    : undefined;
  const sourceDeviceId = sanitizeId(body.sourceDeviceId);
  const sourceDeviceName = sanitizeName(body.sourceDeviceName);
  const platform = sanitizePlatform(body.platform);
  if (!sourceDeviceId) {
    return sendJson(res, 400, { error: "missing_source_device_id" });
  }
  if (!hasBattery && !sourceDeviceName) {
    return sendJson(res, 400, { error: "invalid_status" });
  }

  const previous = room.status || {};
  const sameSource = previous.sourceDeviceId === sourceDeviceId;
  const preservedBattery =
    !hasBattery && sameSource && Number.isFinite(previous.battery)
      ? { battery: previous.battery, charging: !!previous.charging }
      : {};

  room.status = {
    ...preservedBattery,
    ...(hasBattery ? { battery, charging: !!body.charging } : {}),
    sourceDeviceId,
    sourceDeviceName,
    ...(platform ? { platform } : {}),
    at: new Date().toISOString(),
  };
  room.lastActive = Date.now();
  broadcastStatus(room);
  sendJson(res, 200, { ok: true });
}

// ---------------- local peer hints (server-assisted discovery) ----------------
//
// Some office Wi-Fi networks block mDNS/Bonjour discovery. To keep file bytes
// local while still discovering peers, devices can publish short-lived local
// endpoint hints (IPv4 + port) here and fetch the freshest peer hint.

async function handleSetLocalPeer(req, res, room) {
  const body = await readJson(req, res, 8192);
  if (body === undefined) return;

  const deviceId = sanitizeId(body.deviceId);
  const deviceName = sanitizeName(body.deviceName);
  const port = Number(body.port);
  const addresses = sanitizeAddressList(body.addresses);

  if (!deviceId) return sendJson(res, 400, { error: "missing_device_id" });
  if (!room.localPeers) room.localPeers = new Map();

  // A device going idle (e.g. its macOS user session was switched away)
  // withdraws its hint so peers don't try to reach it.
  if (body.active === false) {
    room.localPeers.delete(deviceId);
    room.lastActive = Date.now();
    return sendJson(res, 200, { ok: true });
  }

  if (!Number.isInteger(port) || port < 1 || port > 65535)
    return sendJson(res, 400, { error: "invalid_port" });
  if (addresses.length === 0)
    return sendJson(res, 400, { error: "missing_addresses" });

  room.localPeers.set(deviceId, {
    deviceId,
    deviceName,
    platform: sanitizePlatform(body.platform) || inferPlatform(deviceId),
    port,
    addresses,
    updatedAt: Date.now(),
  });
  room.lastActive = Date.now();
  sendJson(res, 200, { ok: true });
}

function handleGetLocalPeer(res, room, url) {
  if (!room.localPeers) room.localPeers = new Map();
  const excludeDeviceId = sanitizeId(url.searchParams.get("excludeDeviceId") || "");
  const excludePlatform = sanitizePlatform(url.searchParams.get("excludePlatform") || "");
  const now = Date.now();
  let freshest = null;

  for (const [deviceId, peer] of room.localPeers) {
    if (now - peer.updatedAt > localPeerTtlMs) {
      room.localPeers.delete(deviceId);
      continue;
    }
    if (excludeDeviceId && deviceId === excludeDeviceId) continue;
    if (excludePlatform && (peer.platform || inferPlatform(deviceId)) === excludePlatform) continue;
    if (!Array.isArray(peer.addresses) || peer.addresses.length === 0) continue;
    if (!freshest || peer.updatedAt > freshest.updatedAt) freshest = peer;
  }

  sendJson(res, 200, { peer: freshest ? publicLocalPeer(freshest) : null });
}

// ---------------- invite (add another device to an existing room) ----------------
//
// A device that is already paired can mint a fresh 6-digit code that joins the
// SAME room (e.g. a second macOS user profile on the same Mac). The server
// forgot the room key after the original pairing, so the inviting device sends
// it back for the ≤120 s invite window — the same brief trust as v1 pairing.
// The code is claimed through the normal POST /v1/pair/claim and the inviting
// device polls the normal GET /v1/pair/status (Bearer roomToken).

async function handleInvite(req, res, room, roomId) {
  const body = await readJson(req, res);
  if (body === undefined) return;

  const roomKey = typeof body.roomKey === "string" ? body.roomKey.trim() : "";
  if (!/^[A-Za-z0-9_-]{43}$/.test(roomKey)) {
    return sendJson(res, 400, { error: "invalid_room_key" });
  }
  const displayDeviceName = sanitizeName(body.deviceName) || "A device";
  const claimPeerDeviceName = sanitizeName(body.peerDeviceName);

  // One live invite per room: replace any earlier one.
  for (const [code, p] of pairings) {
    if (p.invite && p.roomId === roomId) pairings.delete(code);
  }

  const code = generateUniqueCode();
  pairings.set(code, {
    roomId,
    roomKey,
    token: room.token,
    displayDeviceName,
    claimPeerDeviceName,
    peerDeviceName: "",
    status: "waiting",
    invite: true,
    createdAt: Date.now(),
    attempts: 0,
  });
  room.lastActive = Date.now();

  sendJson(res, 200, {
    code,
    qrValue: buildPairQrValue(code),
    expiresInSec: Math.floor(pairTtlMs / 1000),
  });
}

// ---------------- leave (remove one device, keep the room) ----------------
//
// Unlike unpair, this only removes the calling device: the room and every
// other device stay paired. Peers get an informational `event: leave`.

async function handleLeave(req, res, room) {
  const body = await readJson(req, res);
  if (body === undefined) return;

  const deviceId = sanitizeId(body.deviceId);
  const deviceName = sanitizeName(body.deviceName);
  if (!deviceId) return sendJson(res, 400, { error: "missing_device_id" });

  if (room.localPeers) room.localPeers.delete(deviceId);
  const payload = `event: leave\ndata: ${JSON.stringify({ left: { deviceId, deviceName } })}\n\n`;
  for (const client of [...room.sseClients]) {
    if (client.deviceId === deviceId) {
      room.sseClients.delete(client);
      try {
        client.res.end();
      } catch {
        /* already closed */
      }
      continue;
    }
    try {
      client.res.write(payload);
    } catch {
      /* dropped on next close */
    }
  }
  room.lastActive = Date.now();
  sendJson(res, 200, { ok: true });
}

// ---------------- unpair ----------------
//
// Either device can tear down the pairing. We notify the peer over SSE so its
// UI can react ("Device unpaired"), then drop the room entirely. An offline
// peer won't see the event; it learns lazily (its next request re-creates an
// empty room) — acceptable for v1.

function handleUnpair(res, room, roomId) {
  const payload = `event: unpair\ndata: ${JSON.stringify({ unpaired: true })}\n\n`;
  for (const client of room.sseClients) {
    try {
      client.res.write(payload);
    } catch {
      /* dropped on next close */
    }
  }
  rooms.delete(roomId);
  for (const [code, p] of pairings) {
    if (p.invite && p.roomId === roomId) pairings.delete(code);
  }
  sendJson(res, 200, { ok: true });
}

function broadcastStatus(room) {
  const payload = `event: status\ndata: ${JSON.stringify({ status: room.status })}\n\n`;
  for (const client of room.sseClients) {
    try {
      client.res.write(payload);
    } catch {
      /* dropped on next close */
    }
  }
}

function imageMeta(image) {
  return {
    id: image.id,
    contentType: image.contentType,
    byteSize: image.byteSize,
    thumbnail: image.thumbnail || "", // small encrypted preview, sent with the notification
    sourceDeviceId: image.sourceDeviceId,
    sourceDeviceName: image.sourceDeviceName,
    createdAt: new Date(image.createdAt).toISOString(),
  };
}

function broadcastImage(room, image) {
  // Metadata only — the ciphertext is fetched lazily via GET .../image.
  const payload = `event: image\ndata: ${JSON.stringify({ image: imageMeta(image) })}\n\n`;
  for (const client of room.sseClients) {
    try {
      client.res.write(payload);
    } catch {
      /* dropped on next close */
    }
  }
}

function handleEvents(req, res, room) {
  res.writeHead(200, {
    "Content-Type": "text/event-stream",
    "Cache-Control": "no-cache, no-transform",
    Connection: "keep-alive",
    "X-Accel-Buffering": "no",
  });
  res.write(": connected\n\n");

  // Track which device this stream belongs to, so we can report live delivery.
  const u = new URL(req.url || "/", "http://localhost");
  const deviceId = sanitizeId(u.searchParams.get("deviceId") || "");
  const client = { res, deviceId };
  room.sseClients.add(client);
  room.lastActive = Date.now();

  const keepAlive = setInterval(() => res.write(": keep-alive\n\n"), 25_000);
  req.on("close", () => {
    clearInterval(keepAlive);
    room.sseClients.delete(client);
  });
}

function broadcast(room, clip) {
  const payload = `event: clip\ndata: ${JSON.stringify({ clip: publicClip(clip) })}\n\n`;
  for (const client of room.sseClients) {
    try {
      client.res.write(payload);
    } catch {
      /* dropped on next close */
    }
  }
}

function publicClip(clip) {
  return {
    id: clip.id,
    ciphertext: clip.ciphertext,
    sourceDeviceId: clip.sourceDeviceId,
    sourceDeviceName: clip.sourceDeviceName,
    createdAt: new Date(clip.createdAt).toISOString(),
  };
}

// ---------------- rooms / auth ----------------

function ensureRoom(roomId, token) {
  let room = rooms.get(roomId);
  if (!room) {
    room = {
      token,
      clips: [],
      image: null,
      status: null,
      localPeers: new Map(),
      sseClients: new Set(),
      lastActive: Date.now(),
    };
    rooms.set(roomId, room);
  }
  return room;
}

/**
 * Authorize a room-scoped request. Lazily (re)creates the room on first
 * authenticated contact so devices survive a server restart. Returns the room
 * or null (and sends the error response) on failure.
 */
function authorizeRoom(req, res, roomId) {
  const token = bearerToken(req);
  if (!token) {
    sendJson(res, 401, { error: "unauthorized" });
    return null;
  }
  const existing = rooms.get(roomId);
  if (existing) {
    if (!safeEqual(token, existing.token)) {
      sendJson(res, 401, { error: "unauthorized" });
      return null;
    }
    existing.lastActive = Date.now();
    return existing;
  }
  // Trust-on-first-use: re-establish a room after restart for whoever holds
  // the high-entropy token (only paired devices do).
  return ensureRoom(roomId, token);
}

// ---------------- helpers ----------------

function generateUniqueCode() {
  for (let i = 0; i < 50; i++) {
    const code = String(crypto.randomInt(0, 1_000_000)).padStart(6, "0");
    if (!pairings.has(code)) return code;
  }
  throw new Error("could not allocate pairing code");
}

function buildPairQrValue(code) {
  return `rayclip://pair?code=${encodeURIComponent(code)}&v=1`;
}

function bearerToken(req) {
  const header = req.headers.authorization || "";
  return header.startsWith("Bearer ") ? header.slice(7) : "";
}

function bearerEquals(req, expected) {
  return safeEqual(bearerToken(req), expected);
}

function safeEqual(a, b) {
  const ab = Buffer.from(String(a));
  const bb = Buffer.from(String(b));
  if (ab.length !== bb.length) return false;
  return crypto.timingSafeEqual(ab, bb);
}

function clientIp(req) {
  const xff = req.headers["x-forwarded-for"];
  if (typeof xff === "string" && xff) return xff.split(",")[0].trim();
  return req.socket?.remoteAddress || "unknown";
}

function claimThrottled(ip) {
  const now = Date.now();
  if (now > globalClaim.resetAt)
    globalClaim = { count: 0, resetAt: now + claimWindowMs };
  const rec = claimFailures.get(ip);
  const ipCount = rec && now <= rec.resetAt ? rec.count : 0;
  return globalClaim.count >= claimMaxGlobal || ipCount >= claimMaxPerIp;
}

function recordClaimFailure(ip) {
  const now = Date.now();
  if (now > globalClaim.resetAt)
    globalClaim = { count: 0, resetAt: now + claimWindowMs };
  globalClaim.count += 1;
  let rec = claimFailures.get(ip);
  if (!rec || now > rec.resetAt)
    rec = { count: 0, resetAt: now + claimWindowMs };
  rec.count += 1;
  claimFailures.set(ip, rec);
}

function pruneExpired() {
  const now = Date.now();
  for (const [code, p] of pairings) {
    if (now - p.createdAt > pairTtlMs) pairings.delete(code);
  }
  for (const [roomId, room] of rooms) {
    pruneRoomClips(room);
    if (room.image && now - room.image.createdAt > imageTtlMs)
      room.image = null;
    if (!room.localPeers) room.localPeers = new Map();
    for (const [deviceId, peer] of room.localPeers) {
      if (now - peer.updatedAt > localPeerTtlMs) room.localPeers.delete(deviceId);
    }
    if (room.sseClients.size === 0 && now - room.lastActive > roomIdleMs) {
      rooms.delete(roomId);
    }
  }
  for (const [ip, rec] of claimFailures) {
    if (now > rec.resetAt) claimFailures.delete(ip);
  }
}

function pruneRoomClips(room) {
  const now = Date.now();
  while (room.clips.length > 0 && now - room.clips[0].createdAt > clipTtlMs) {
    room.clips.shift();
  }
}

function base64url(buf) {
  return buf
    .toString("base64")
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

function sendJson(res, statusCode, body) {
  const payload = JSON.stringify(body);
  res.writeHead(statusCode, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(payload),
    // Responses can carry room keys/tokens and ciphertext — never cache them,
    // and don't let content sniffing reinterpret the type.
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
  });
  res.end(payload);
}

async function readJson(req, res, maxBytes = 65536) {
  let raw;
  try {
    raw = await readRequestBody(req, maxBytes);
  } catch {
    sendJson(res, 413, { error: "request_too_large" });
    return undefined;
  }
  try {
    return JSON.parse(raw || "{}");
  } catch {
    sendJson(res, 400, { error: "invalid_json" });
    return undefined;
  }
}

function readRequestBody(req, maxBytes) {
  return new Promise((resolve, reject) => {
    let total = 0;
    const chunks = [];
    req.on("data", (chunk) => {
      total += chunk.length;
      if (total > maxBytes) {
        reject(new Error("request_too_large"));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    req.on("error", reject);
  });
}

function sanitizeId(value) {
  if (typeof value !== "string") return "";
  return value
    .trim()
    .replace(/[^a-zA-Z0-9._:-]/g, "")
    .slice(0, 120);
}

function sanitizeName(value) {
  if (typeof value !== "string") return "";
  return value.trim().slice(0, 120);
}

function sanitizePlatform(value) {
  if (typeof value !== "string") return "";
  const platform = value.trim().toLowerCase();
  return platform === "android" || platform === "mac" ? platform : "";
}

// Older clients don't send `platform` with local-peer hints; their device ids
// are prefixed ("mac-…" / "android-…") so we can still tell them apart.
function inferPlatform(deviceId) {
  const id = String(deviceId || "").toLowerCase();
  if (id.startsWith("mac-")) return "mac";
  if (id.startsWith("android-")) return "android";
  return "";
}

function sanitizeAddressList(value) {
  if (!Array.isArray(value)) return [];
  const out = [];
  const seen = new Set();
  for (const raw of value) {
    const ip = sanitizeIPv4(raw);
    if (!ip || seen.has(ip)) continue;
    seen.add(ip);
    out.push(ip);
    if (out.length >= 16) break;
  }
  return out;
}

function sanitizeIPv4(value) {
  const s = String(value || "").trim();
  if (!/^\d{1,3}(?:\.\d{1,3}){3}$/.test(s)) return "";
  const parts = s.split(".").map((n) => Number(n));
  if (parts.some((n) => !Number.isInteger(n) || n < 0 || n > 255)) return "";
  return parts.join(".");
}

function publicLocalPeer(peer) {
  return {
    deviceId: peer.deviceId,
    deviceName: peer.deviceName,
    port: peer.port,
    addresses: peer.addresses,
    updatedAt: new Date(peer.updatedAt).toISOString(),
  };
}

function sanitizeContentType(value) {
  if (typeof value !== "string") return "";
  const v = value.trim().toLowerCase();
  return /^image\/(png|jpeg|jpg|webp|gif)$/.test(v) ? v : "";
}

function loadEnv() {
  const cwdEnv = path.resolve(process.cwd(), ".env");
  const moduleEnv = path.resolve(
    path.dirname(fileURLToPath(import.meta.url)),
    "../.env",
  );
  const envPath = fs.existsSync(cwdEnv) ? cwdEnv : moduleEnv;
  if (!fs.existsSync(envPath)) return;

  for (const row of fs.readFileSync(envPath, "utf8").split("\n")) {
    const trimmed = row.trim();
    if (!trimmed || trimmed.startsWith("#")) continue;
    const i = trimmed.indexOf("=");
    if (i === -1) continue;
    const key = trimmed.slice(0, i).trim();
    const value = trimmed.slice(i + 1).trim();
    if (key && process.env[key] === undefined) process.env[key] = value;
  }
}
