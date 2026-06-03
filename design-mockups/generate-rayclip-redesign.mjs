import { mkdirSync, writeFileSync, existsSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { join } from "node:path";

const OUT = new URL("./rayclip-redesign/", import.meta.url).pathname;
mkdirSync(OUT, { recursive: true });

const colors = {
  ink: "#15171A",
  muted: "#68717D",
  faint: "#9AA4B2",
  line: "#DDE4EC",
  card: "#FFFFFF",
  bg: "#F6F9FC",
  blue: "#0A84FF",
  blueSoft: "#E7F2FF",
  green: "#30D158",
  greenSoft: "#E8F8EE",
  amber: "#FF9F0A",
  amberSoft: "#FFF3DF",
  red: "#FF453A",
  androidBg: "#F7F9FE",
  androidInk: "#1B1B20",
  androidMuted: "#626874",
  androidBlue: "#116DCA",
  androidBlueSoft: "#DDEEFF",
};

const esc = (value) =>
  String(value).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

function svg(width, height, body, extraDefs = "") {
  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">
  <defs>
    <filter id="shadow" x="-20%" y="-20%" width="140%" height="150%">
      <feDropShadow dx="0" dy="20" stdDeviation="22" flood-color="#203040" flood-opacity="0.18"/>
      <feDropShadow dx="0" dy="2" stdDeviation="4" flood-color="#203040" flood-opacity="0.14"/>
    </filter>
    <filter id="softShadow" x="-18%" y="-18%" width="136%" height="140%">
      <feDropShadow dx="0" dy="8" stdDeviation="12" flood-color="#0A2240" flood-opacity="0.12"/>
    </filter>
    <linearGradient id="macWash" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#F8FCFF"/>
      <stop offset="1" stop-color="#EEF5FC"/>
    </linearGradient>
    <linearGradient id="blueGrad" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#0A84FF"/>
      <stop offset="1" stop-color="#0063D7"/>
    </linearGradient>
    <linearGradient id="androidWash" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#FAFCFF"/>
      <stop offset="1" stop-color="#F1F6FC"/>
    </linearGradient>
    ${extraDefs}
  </defs>
  <rect width="${width}" height="${height}" fill="${colors.bg}"/>
  ${body}
</svg>`;
}

function rect(x, y, w, h, r, fill, stroke = "", sw = 1, attrs = "") {
  return `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${fill}"${stroke ? ` stroke="${stroke}" stroke-width="${sw}"` : ""} ${attrs}/>`;
}

function circle(x, y, r, fill, attrs = "") {
  return `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" ${attrs}/>`;
}

function text(s, x, y, size = 16, color = colors.ink, weight = 400, attrs = "") {
  return `<text x="${x}" y="${y}" font-family="SF Pro Text, Inter, Arial, sans-serif" font-size="${size}" font-weight="${weight}" fill="${color}" ${attrs}>${esc(s)}</text>`;
}

function mono(s, x, y, size = 16, color = colors.ink, weight = 600, attrs = "") {
  return `<text x="${x}" y="${y}" font-family="SF Mono, ui-monospace, Menlo, monospace" font-size="${size}" font-weight="${weight}" fill="${color}" ${attrs}>${esc(s)}</text>`;
}

function line(x1, y1, x2, y2, color = colors.line, sw = 1, attrs = "") {
  return `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${color}" stroke-width="${sw}" ${attrs}/>`;
}

function check(x, y, size = 18, color = "#FFFFFF", sw = 4) {
  const s = size / 24;
  return `<path d="M${x + 5 * s} ${y + 12.5 * s} L${x + 10 * s} ${y + 17.5 * s} L${x + 20 * s} ${y + 6.5 * s}" fill="none" stroke="${color}" stroke-width="${sw * s}" stroke-linecap="round" stroke-linejoin="round"/>`;
}

function paperclip(x, y, size = 28, color = colors.blue, sw = 3) {
  const s = size / 32;
  return `<g transform="translate(${x} ${y}) scale(${s})" fill="none" stroke="${color}" stroke-width="${sw}" stroke-linecap="round" stroke-linejoin="round">
    <path d="M10 17.5 20.4 7.1a5.1 5.1 0 0 1 7.2 7.2L14.8 27.1a8.4 8.4 0 1 1-11.9-11.9L16.6 1.5"/>
    <path d="M21.9 12.8 9.2 25.5a3.1 3.1 0 0 1-4.4-4.4L17.4 8.5"/>
  </g>`;
}

function tinyIcon(kind, x, y, color = colors.muted) {
  if (kind === "phone") {
    return `<g fill="none" stroke="${color}" stroke-width="1.7" stroke-linecap="round">
      <rect x="${x}" y="${y}" width="16" height="24" rx="4"/>
      <line x1="${x + 6}" y1="${y + 20}" x2="${x + 10}" y2="${y + 20}"/>
    </g>`;
  }
  if (kind === "laptop") {
    return `<g fill="none" stroke="${color}" stroke-width="1.7" stroke-linejoin="round">
      <rect x="${x + 2}" y="${y + 3}" width="22" height="14" rx="2"/>
      <path d="M${x} ${y + 21}h28l-3 -4H${x + 3}z"/>
    </g>`;
  }
  if (kind === "lock") {
    return `<g fill="none" stroke="${color}" stroke-width="1.8" stroke-linecap="round">
      <rect x="${x + 2}" y="${y + 10}" width="22" height="17" rx="4"/>
      <path d="M${x + 7} ${y + 10}V${y + 7}a6 6 0 0 1 12 0v3"/>
    </g>`;
  }
  if (kind === "image") {
    return `<g fill="none" stroke="${color}" stroke-width="1.8" stroke-linejoin="round">
      <rect x="${x}" y="${y + 2}" width="26" height="20" rx="4"/>
      <path d="M${x + 4} ${y + 19}l6-6 5 5 3-3 5 4"/>
      <circle cx="${x + 19}" cy="${y + 8}" r="2"/>
    </g>`;
  }
  if (kind === "spark") {
    return `<g fill="none" stroke="${color}" stroke-width="1.8" stroke-linecap="round">
      <path d="M${x + 12} ${y}v8M${x + 12} ${y + 16}v8M${x} ${y + 12}h8M${x + 16} ${y + 12}h8"/>
      <path d="M${x + 4} ${y + 4}l5 5M${x + 15} ${y + 15}l5 5M${x + 20} ${y + 4}l-5 5M${x + 9} ${y + 15}l-5 5"/>
    </g>`;
  }
  return "";
}

function pill(x, y, w, label, dotColor, fill = "#EEF3F8", color = colors.muted) {
  return `${rect(x, y, w, 34, 17, fill)}
    ${circle(x + 18, y + 17, 5.5, dotColor)}
    ${text(label, x + 32, y + 22, 15, color, 650)}`;
}

function macButton(x, y, w, label, fill, color = "#FFFFFF", icon = "") {
  return `${rect(x, y, w, 48, 10, fill)}
    ${icon}
    ${text(label, x + w / 2, y + 30, 17, color, 650, 'text-anchor="middle"')}`;
}

function rowSwitch(x, y, label, sublabel, on = true) {
  const track = on ? colors.green : "#CBD3DC";
  const knob = on ? x + 337 : x + 309;
  return `${text(label, x, y + 20, 17, colors.ink, 650)}
    ${text(sublabel, x, y + 44, 13, colors.muted, 450)}
    ${rect(x + 302, y + 5, 66, 34, 17, track)}
    ${circle(knob, y + 22, 14, "#FFFFFF", 'filter="url(#softShadow)"')}`;
}

function macWindowChrome(width, title) {
  return `${rect(0, 0, width, 56, 0, "#FFFFFF")}
    ${circle(30, 28, 8, "#FF5F57", 'stroke="#E0443E" stroke-width="1"')}
    ${circle(58, 28, 8, "#FFBD2E", 'stroke="#DEA123" stroke-width="1"')}
    ${circle(86, 28, 8, "#28C840", 'stroke="#21A235" stroke-width="1"')}
    ${text(title, 130, 35, 18, "#5F6368", 700)}
    ${line(0, 56, width, 56, colors.line)}`;
}

function macMenu() {
  const body = `
    <rect width="760" height="620" fill="#EEF4FA"/>
    ${rect(72, 34, 616, 552, 28, "url(#macWash)", "#BCCAD7", 1, 'filter="url(#shadow)"')}
    ${paperclip(106, 76, 30)}
    ${text("RayClip", 152, 98, 27, colors.ink, 760)}
    ${pill(522, 66, 116, "Synced", colors.green)}
    ${line(72, 126, 688, 126, "#D5DEE8")}

    ${text("LAST CLIP", 106, 169, 14, colors.faint, 780)}
    ${rect(106, 190, 526, 118, 9, "#FFFFFF", "#E1E8EF", 1)}
    ${rect(124, 209, 38, 38, 8, colors.blueSoft)}
    ${tinyIcon("laptop", 130, 216, colors.blue)}
    ${text("https://x.com/i/status/2060039966982316269", 176, 230, 18, colors.ink, 560)}
    ${text("Rishi Pixel 9a", 176, 263, 15, colors.muted, 560)}
    ${text("Now", 584, 263, 15, colors.muted, 560, 'text-anchor="end"')}
    ${rect(176, 276, 88, 22, 11, colors.greenSoft)}
    ${text("Copied", 198, 292, 12, "#17803B", 700)}

    ${text("SCREENSHOT READY", 106, 346, 14, colors.faint, 780)}
    ${rect(106, 366, 526, 84, 9, "#FFFFFF", "#E1E8EF", 1)}
    ${tinyIcon("image", 126, 392, colors.blue)}
    ${text("Screenshot from Pixel 9a", 176, 398, 17, colors.ink, 650)}
    ${text("Copy to clipboard or save to Downloads", 176, 423, 13, colors.muted, 450)}
    ${rect(494, 389, 104, 36, 8, colors.blue)}
    ${text("Copy", 546, 412, 14, "#FFFFFF", 720, 'text-anchor="middle"')}

    ${line(72, 478, 688, 478, "#D5DEE8")}
    ${text("Settings", 146, 524, 19, colors.ink, 560)}
    ${text("Pause for 15 min", 340, 524, 19, colors.ink, 560)}
    ${text("Quit", 572, 524, 19, colors.ink, 560)}
    ${rect(106, 496, 30, 30, 8, "#EDF2F7")}
    ${rect(300, 496, 30, 30, 8, "#EDF2F7")}
    ${rect(532, 496, 30, 30, 8, "#EDF2F7")}
    ${line(121, 504, 121, 518, colors.muted, 2)}
    ${line(114, 511, 128, 511, colors.muted, 2)}
    ${line(310, 511, 322, 511, colors.muted, 2)}
    ${line(542, 504, 554, 516, colors.muted, 2)}
    ${line(554, 504, 542, 516, colors.muted, 2)}
  `;
  return svg(760, 620, body);
}

function macSettingsUnpaired() {
  const body = `
    ${rect(40, 30, 1020, 740, 24, "#FFFFFF", "#C9D2DC", 1, 'filter="url(#shadow)"')}
    <g transform="translate(40 30)">
      ${macWindowChrome(1020, "RayClip")}
      ${rect(0, 56, 228, 684, 0, "#F2F6FA")}
      ${paperclip(32, 92, 34)}
      ${text("RayClip", 82, 116, 25, colors.ink, 760)}
      ${text("Clipboard sync", 82, 140, 15, colors.muted, 500)}

      ${rect(20, 190, 188, 44, 8, colors.blueSoft)}
      ${text("Pairing", 64, 219, 16, colors.blue, 750)}
      ${circle(44, 212, 7, colors.blue)}
      ${text("Sync", 64, 272, 16, colors.muted, 600)}
      ${text("Privacy", 64, 322, 16, colors.muted, 600)}
      ${text("Advanced", 64, 372, 16, colors.muted, 600)}

      <g transform="translate(274 104)">
        ${pill(0, 0, 132, "Not paired", colors.amber, colors.amberSoft, "#A15C00")}
        ${text("Pair your Android phone", 0, 86, 34, colors.ink, 760)}
        ${text("Create a private link between this Mac and your phone.", 0, 122, 18, colors.muted, 460)}

        ${rect(0, 160, 648, 284, 10, "#FFFFFF", "#DDE6EF", 1, 'filter="url(#softShadow)"')}
        ${text("This Mac", 28, 204, 18, colors.ink, 740)}
        ${rect(28, 226, 592, 50, 8, "#F8FAFC", "#DCE5EE", 1)}
        ${text("Rishi's MacBook Air", 46, 258, 18, colors.ink, 560)}
        ${text("Shown on your phone when a clip arrives.", 28, 306, 14, colors.muted, 450)}
        ${macButton(28, 338, 282, "Show pairing code", "url(#blueGrad)", "#FFFFFF")}
        ${macButton(326, 338, 294, "Enter phone code", "#EDF2F7", colors.ink)}

        ${rect(0, 472, 648, 124, 10, "#F8FBFE", "#DDE6EF", 1)}
        ${tinyIcon("lock", 28, 505, colors.blue)}
        ${text("End-to-end encrypted after pairing", 72, 524, 17, colors.ink, 680)}
        ${text("The relay moves encrypted packets. Pairing keys stay on your devices.", 72, 551, 14, colors.muted, 450)}
      </g>
    </g>
  `;
  return svg(1100, 820, body);
}

function macSettingsPaired() {
  const body = `
    ${rect(40, 30, 1020, 740, 24, "#FFFFFF", "#C9D2DC", 1, 'filter="url(#shadow)"')}
    <g transform="translate(40 30)">
      ${macWindowChrome(1020, "RayClip")}
      ${rect(0, 56, 228, 684, 0, "#F2F6FA")}
      ${paperclip(32, 92, 34)}
      ${text("RayClip", 82, 116, 25, colors.ink, 760)}
      ${text("Clipboard sync", 82, 140, 15, colors.muted, 500)}
      ${rect(20, 190, 188, 44, 8, colors.blueSoft)}
      ${text("Overview", 64, 219, 16, colors.blue, 750)}
      ${text("Sync", 64, 272, 16, colors.muted, 600)}
      ${text("Privacy", 64, 322, 16, colors.muted, 600)}
      ${text("Advanced", 64, 372, 16, colors.muted, 600)}

      <g transform="translate(274 92)">
        ${rect(0, 0, 648, 130, 10, "#FFFFFF", "#DDE6EF", 1, 'filter="url(#softShadow)"')}
        ${circle(46, 65, 30, colors.green)}
        ${check(31, 50, 30)}
        ${text("Connected to Rishi Pixel 9a", 96, 58, 26, colors.ink, 760)}
        ${text("Clipboard and screenshot requests are active.", 96, 88, 16, colors.muted, 450)}
        ${pill(490, 48, 110, "Live", colors.green, colors.greenSoft, "#167E3B")}

        ${rect(0, 160, 314, 156, 10, "#FFFFFF", "#DDE6EF", 1)}
        ${text("Last clip", 24, 198, 17, colors.ink, 740)}
        ${text("https://x.com/i/status/206003996...", 24, 232, 16, colors.ink, 520)}
        ${text("from Pixel 9a - just now", 24, 262, 14, colors.muted, 450)}
        ${rect(24, 282, 78, 28, 7, colors.blue)}
        ${text("Copy", 63, 301, 13, "#FFFFFF", 700, 'text-anchor="middle"')}

        ${rect(334, 160, 314, 156, 10, "#FFFFFF", "#DDE6EF", 1)}
        ${text("Screenshot inbox", 358, 198, 17, colors.ink, 740)}
        ${text("1 item waiting from Android", 358, 232, 16, colors.ink, 520)}
        ${text("Copy or download from the menu bar.", 358, 262, 14, colors.muted, 450)}
        ${rect(358, 282, 120, 28, 7, "#EDF2F7")}
        ${text("Open menu", 418, 301, 13, colors.ink, 700, 'text-anchor="middle"')}

        ${rect(0, 344, 648, 184, 10, "#FFFFFF", "#DDE6EF", 1)}
        ${text("Settings", 24, 382, 18, colors.ink, 740)}
        ${rowSwitch(24, 402, "Launch RayClip at login", "Start syncing when this Mac starts.", true)}
        ${line(24, 472, 624, 472)}
        ${text("This Mac's name", 24, 506, 15, colors.ink, 680)}
        ${rect(176, 484, 356, 40, 8, "#F8FAFC", "#DCE5EE", 1)}
        ${text("Rishi's MacBook Air", 194, 510, 15, colors.ink, 520)}

        ${rect(0, 556, 164, 42, 9, "#FFF1F0", "#FFD3CF", 1)}
        ${text("Unpair device", 82, 583, 15, "#B3261E", 680, 'text-anchor="middle"')}
      </g>
    </g>
  `;
  return svg(1100, 820, body);
}

function macNotch() {
  const body = `
    <rect width="1600" height="480" fill="#EAF1F8"/>
    ${rect(0, 0, 1600, 44, 0, "#0A5CBF")}
    ${text("RayClip", 56, 30, 17, "#FFFFFF", 700)}
    ${text("Sat 30 May 09:38", 1430, 30, 16, "#FFFFFF", 650)}
    ${rect(485, 0, 630, 248, 0, "#050607")}
    ${rect(485, 0, 630, 248, 28, "#050607")}
    ${circle(525, 28, 17, "#1B1D21")}
    ${circle(1074, 28, 17, "#1B1D21")}
    ${text("Copied from Rishi Pixel 9a", 800, 72, 19, "#FFFFFF", 750, 'text-anchor="middle"')}
    ${rect(666, 100, 268, 32, 16, "#132E22")}
    ${circle(688, 116, 6, colors.green)}
    ${text("Encrypted clipboard sync", 716, 122, 14, "#BCE8C9", 650)}
    ${text("https://x.com/i/status/2060039966982316269", 800, 186, 21, "#FFFFFF", 720, 'text-anchor="middle"')}
    ${text("Ready to paste on this Mac", 800, 216, 15, "#AEB7C2", 520, 'text-anchor="middle"')}
  `;
  return svg(1600, 480, body);
}

function phoneShell(inner) {
  return svg(432, 936, `
    <rect width="432" height="936" fill="#DCE6F2"/>
    ${rect(12, 12, 408, 912, 36, "#0B1220")}
    ${rect(18, 18, 396, 900, 31, "url(#androidWash)")}
    ${rect(159, 28, 114, 24, 12, "#0B1220")}
    ${text("9:38", 44, 55, 13, colors.androidInk, 700)}
    ${circle(362, 50, 4, colors.androidInk)}
    ${circle(376, 50, 4, colors.androidInk)}
    ${rect(389, 45, 18, 9, 3, "none", colors.androidInk, 1.5)}
    <g transform="translate(36 88)">${inner}</g>
  `);
}

function androidButton(x, y, w, label, fill, color = "#FFFFFF") {
  return `${rect(x, y, w, 52, 26, fill)}
    ${text(label, x + w / 2, y + 33, 16, color, 760, 'text-anchor="middle"')}`;
}

function androidUnpaired() {
  const inner = `
    ${rect(0, 0, 360, 52, 0, "transparent")}
    ${paperclip(0, 2, 34, colors.androidBlue, 2.6)}
    ${text("RayClip", 46, 31, 30, colors.androidInk, 760)}
    ${pill(224, 3, 118, "Not paired", colors.amber, colors.amberSoft, "#8C5200")}

    ${rect(0, 86, 360, 128, 8, colors.card, "#E0E7F0", 1)}
    ${text("This phone", 20, 123, 16, colors.androidMuted, 700)}
    ${text("Rishi Pixel 9a", 20, 162, 24, colors.androidInk, 650)}
    ${rect(276, 120, 48, 48, 24, colors.androidBlueSoft)}
    ${tinyIcon("phone", 292, 132, colors.androidBlue)}

    ${rect(0, 238, 360, 292, 8, colors.card, "#E0E7F0", 1, 'filter="url(#softShadow)"')}
    ${text("Pair a device", 20, 279, 25, colors.androidInk, 760)}
    ${text("Use a short code from your Mac or show one here.", 20, 309, 15, colors.androidMuted, 450)}
    ${androidButton(20, 344, 320, "Show phone code", colors.androidBlue)}
    ${androidButton(20, 412, 320, "Enter Mac code", colors.androidBlueSoft, colors.androidBlue)}
    ${line(20, 492, 340, 492, "#E2E8F0")}
    ${tinyIcon("lock", 22, 505, "#17803B")}
    ${text("Private after pairing", 58, 526, 15, colors.androidInk, 700)}
    ${text("Keys stay on your devices.", 58, 549, 13, colors.androidMuted, 450)}

    ${rect(0, 562, 360, 92, 8, "#F8FBFF", "#E0E7F0", 1)}
    ${text("Server", 20, 598, 16, colors.androidMuted, 700)}
    ${text("rayclip.onrender.com", 20, 630, 17, colors.androidInk, 560)}
    ${rect(272, 592, 68, 32, 16, "#EEF3F8")}
    ${text("Edit", 306, 613, 13, colors.androidBlue, 740, 'text-anchor="middle"')}

    ${text("Sync starts after one successful pairing.", 180, 772, 14, colors.androidMuted, 500, 'text-anchor="middle"')}
  `;
  return phoneShell(inner);
}

function androidPaired() {
  const inner = `
    ${paperclip(0, 2, 34, colors.androidBlue, 2.6)}
    ${text("RayClip", 46, 31, 30, colors.androidInk, 760)}
    ${pill(242, 3, 100, "Live", colors.green, colors.greenSoft, "#167E3B")}

    ${rect(0, 78, 360, 128, 8, colors.card, "#E0E7F0", 1, 'filter="url(#softShadow)"')}
    ${circle(36, 142, 25, colors.green)}
    ${check(23, 129, 26)}
    ${text("Paired with MacBook Air", 78, 132, 21, colors.androidInk, 760)}
    ${text("Last sync just now", 78, 162, 14, colors.androidMuted, 520)}

    ${rect(0, 230, 360, 114, 8, colors.card, "#E0E7F0", 1)}
    ${text("Recent clip", 20, 268, 16, colors.androidMuted, 700)}
    ${text("https://x.com/i/status/206003996...", 20, 303, 17, colors.androidInk, 560)}
    ${text("Sent to Mac - 0 seconds ago", 20, 329, 13, colors.androidMuted, 450)}

    ${rect(0, 368, 360, 160, 8, colors.card, "#E0E7F0", 1)}
    ${text("Clipboard", 20, 405, 21, colors.androidInk, 760)}
    ${text("Floating RayClip button", 20, 446, 16, colors.androidInk, 620)}
    ${text("Send copied text from any app.", 20, 470, 13, colors.androidMuted, 450)}
    ${rect(282, 430, 58, 32, 16, colors.androidBlue)}
    ${circle(324, 446, 12, "#FFFFFF")}
    ${line(20, 493, 340, 493, "#E2E8F0")}
    ${text("Text selection action", 20, 515, 16, colors.androidInk, 620)}
    ${rect(274, 495, 66, 28, 14, colors.greenSoft)}
    ${text("On", 307, 514, 13, "#167E3B", 760, 'text-anchor="middle"')}

    ${rect(0, 552, 360, 144, 8, colors.card, "#E0E7F0", 1)}
    ${text("Screenshot sync", 20, 589, 21, colors.androidInk, 760)}
    ${text("Ask before sending screenshots.", 20, 617, 13, colors.androidMuted, 450)}
    ${rect(20, 646, 320, 44, 22, "#EEF3F8", "#D7E1EC", 1)}
    ${rect(128, 648, 105, 40, 20, colors.androidBlue)}
    ${text("Off", 73, 674, 14, colors.androidMuted, 720, 'text-anchor="middle"')}
    ${text("Ask", 180, 674, 14, "#FFFFFF", 760, 'text-anchor="middle"')}
    ${text("Auto", 286, 674, 14, colors.androidMuted, 720, 'text-anchor="middle"')}

    ${rect(0, 704, 360, 52, 26, colors.androidBlueSoft)}
    ${text("Open Android permissions", 180, 737, 16, colors.androidBlue, 760, 'text-anchor="middle"')}
    ${rect(0, 776, 172, 52, 26, "#FFFFFF", "#CED8E4", 1)}
    ${text("Pause sync", 86, 809, 15, colors.androidInk, 740, 'text-anchor="middle"')}
    ${rect(188, 776, 172, 52, 26, "#FFF1F0", "#FFD3CF", 1)}
    ${text("Unpair", 274, 809, 15, "#B3261E", 740, 'text-anchor="middle"')}
  `;
  return phoneShell(inner);
}

const files = [
  ["mac-menu-redesign.svg", macMenu()],
  ["mac-settings-unpaired-redesign.svg", macSettingsUnpaired()],
  ["mac-settings-paired-redesign.svg", macSettingsPaired()],
  ["mac-notch-redesign.svg", macNotch()],
  ["android-unpaired-redesign.svg", androidUnpaired()],
  ["android-paired-redesign.svg", androidPaired()],
];

for (const [name, content] of files) {
  writeFileSync(join(OUT, name), content, "utf8");
}

const rsvg = existsSync("/opt/homebrew/bin/rsvg-convert")
  ? "/opt/homebrew/bin/rsvg-convert"
  : "rsvg-convert";

for (const [name] of files) {
  const svgPath = join(OUT, name);
  const pngPath = join(OUT, name.replace(/\.svg$/, ".png"));
  execFileSync(rsvg, [svgPath, "-o", pngPath]);
}

const pngs = files.map(([name]) => join(OUT, name.replace(/\.svg$/, ".png")));
const montage = existsSync("/opt/homebrew/bin/magick") ? "/opt/homebrew/bin/magick" : "magick";
execFileSync(montage, [
  "montage",
  ...pngs,
  "-background",
  "#F3F7FB",
  "-geometry",
  "+32+32",
  "-tile",
  "2x3",
  join(OUT, "rayclip-redesign-overview.png"),
]);

console.log(`Generated ${files.length} SVGs, ${files.length} PNGs, and overview in ${OUT}`);
