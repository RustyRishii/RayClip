const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const root = __dirname;
process.env.XDG_CACHE_HOME = path.join(root, ".cache");
fs.mkdirSync(process.env.XDG_CACHE_HOME, { recursive: true });

const out = {
  apple: path.join(root, "apple", "mac", "2880x1800"),
  google: path.join(root, "google", "phone", "1080x1920"),
  feature: path.join(root, "google", "feature-graphic", "1024x500"),
  sources: path.join(root, "sources"),
};

for (const dir of Object.values(out)) fs.mkdirSync(dir, { recursive: true });

const colors = {
  black: "#050505",
  deep: "#0D0D0D",
  panel: "#111111",
  panel2: "#171717",
  border: "#2B2B2B",
  line: "#3A3A3A",
  white: "#FFFFFF",
  soft: "#F4F4F4",
  muted: "#A8A8A8",
  dim: "#707070",
  success: "#34C759",
  warn: "#FFCC00",
};

function esc(value) {
  return String(value)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function attrs(obj) {
  return Object.entries(obj)
    .filter(([, v]) => v !== undefined && v !== null)
    .map(([k, v]) => `${k}="${esc(v)}"`)
    .join(" ");
}

function textLines(lines, x, y, opts = {}) {
  const {
    size = 72,
    weight = 800,
    fill = colors.white,
    anchor = "start",
    lineHeight = 1.14,
    opacity = 1,
    family = "Inter, SF Pro Display, -apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif",
  } = opts;
  return lines
    .map((line, index) => {
      const dy = index === 0 ? 0 : size * lineHeight;
      return `<text ${attrs({
        x,
        y: y + dy,
        "font-family": family,
        "font-size": size,
        "font-weight": weight,
        fill,
        opacity,
        "text-anchor": anchor,
      })}>${esc(line)}</text>`;
    })
    .join("");
}

function paperclipPath(x, y, scale = 1, stroke = colors.white, width = 18) {
  const d =
    "M61.5 25.5L28.8 58.2C19.7 67.3 19.7 82.1 28.8 91.2C37.9 100.3 52.7 100.3 61.8 91.2L100.2 52.8C113.4 39.6 113.4 18.4 100.2 5.2C87 -8 65.8 -8 52.6 5.2L14.2 43.6C-3.7 61.5 -3.7 90.5 14.2 108.4C32.1 126.3 61.1 126.3 79 108.4L106.6 80.8";
  return `<path d="${d}" transform="translate(${x} ${y}) scale(${scale})" fill="none" stroke="${stroke}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"/>`;
}

function icon(x, y, size = 150) {
  const cutout = "#050505";
  return `
    <g transform="translate(${x} ${y})">
      <rect width="${size}" height="${size}" rx="${size * 0.24}" fill="url(#iconGrad)"/>
      <rect x="${size * 0.03}" y="${size * 0.03}" width="${size * 0.94}" height="${size * 0.94}" rx="${size * 0.22}" fill="none" stroke="#222" stroke-width="${size * 0.012}"/>
      <rect x="${size * 0.42}" y="${size * 0.16}" width="${size * 0.34}" height="${size * 0.64}" rx="${size * 0.17}" fill="${colors.white}"/>
      <rect x="${size * 0.5}" y="${size * 0.24}" width="${size * 0.18}" height="${size * 0.48}" rx="${size * 0.09}" fill="${cutout}"/>
      <rect x="${size * 0.25}" y="${size * 0.3}" width="${size * 0.36}" height="${size * 0.58}" rx="${size * 0.18}" fill="${colors.white}"/>
      <rect x="${size * 0.33}" y="${size * 0.38}" width="${size * 0.2}" height="${size * 0.42}" rx="${size * 0.1}" fill="${cutout}"/>
      <rect x="${size * 0.42}" y="${size * 0.16}" width="${size * 0.18}" height="${size * 0.14}" rx="${size * 0.04}" fill="${cutout}"/>
      <rect x="${size * 0.43}" y="${size * 0.78}" width="${size * 0.17}" height="${size * 0.12}" rx="${size * 0.04}" fill="${cutout}"/>
    </g>`;
}

function bg(w, h, inverted = false) {
  if (inverted) {
    return `<rect width="${w}" height="${h}" fill="${colors.soft}"/>
      <circle cx="${w * 0.86}" cy="${h * 0.05}" r="${Math.min(w, h) * 0.24}" fill="#E8E8E8"/>
      <circle cx="${w * 0.1}" cy="${h * 0.92}" r="${Math.min(w, h) * 0.18}" fill="#FFFFFF"/>`;
  }
  return `<rect width="${w}" height="${h}" fill="${colors.black}"/>
    <circle cx="${w * 0.85}" cy="${h * 0.07}" r="${Math.min(w, h) * 0.22}" fill="#151515"/>
    <circle cx="${w * 0.08}" cy="${h * 0.9}" r="${Math.min(w, h) * 0.17}" fill="#101010"/>`;
}

function phoneMock(x, y, width, height, variant = "home", tilt = 0) {
  const r = width * 0.12;
  const cx = x + width / 2;
  const cy = y + height / 2;
  return `
  <g transform="rotate(${tilt} ${cx} ${cy})">
    <rect x="${x - width * 0.025}" y="${y - height * 0.018}" width="${width * 1.05}" height="${height * 1.036}" rx="${r * 1.1}" fill="#0A0A0A"/>
    <rect x="${x}" y="${y}" width="${width}" height="${height}" rx="${r}" fill="#F8F8F8"/>
    <rect x="${x + width * 0.08}" y="${y + height * 0.035}" width="${width * 0.84}" height="${height * 0.018}" rx="${width * 0.018}" fill="#D9D9D9"/>
    ${phoneContent(x, y, width, height, variant)}
  </g>`;
}

function phoneContent(x, y, w, h, variant) {
  const top = y + h * 0.09;
  const left = x + w * 0.09;
  const right = x + w * 0.91;
  const navY = y + h * 0.9;
  const title = {
    home: "Paired with MacBook",
    files: "Send files",
    shots: "Screenshots",
    pair: "Scan to pair",
    history: "History",
    settings: "Settings",
  }[variant] || "Rayclip";
  const cards =
    variant === "files"
      ? fileList(left, top + h * 0.13, w * 0.82, h * 0.34)
      : variant === "shots"
        ? screenshotGrid(left, top + h * 0.14, w * 0.82, h * 0.42)
        : variant === "pair"
          ? qrCard(left, top + h * 0.15, w * 0.82, h * 0.42)
          : variant === "history"
            ? historyRows(left, top + h * 0.14, w * 0.82)
            : homeCards(left, top + h * 0.14, w * 0.82);
  return `
    <text x="${left}" y="${top}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.055}" font-weight="800" fill="#050505">${esc(title)}</text>
    <circle cx="${left + w * 0.015}" cy="${top + h * 0.055}" r="${w * 0.014}" fill="${colors.success}"/>
    <text x="${left + w * 0.045}" y="${top + h * 0.064}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.032}" font-weight="700" fill="#555">Connected</text>
    ${cards}
    <rect x="${left}" y="${navY}" width="${right - left}" height="${h * 0.06}" rx="${h * 0.03}" fill="#111"/>
    <circle cx="${left + w * 0.16}" cy="${navY + h * 0.03}" r="${w * 0.022}" fill="#fff"/>
    <circle cx="${left + w * 0.41}" cy="${navY + h * 0.03}" r="${w * 0.019}" fill="#777"/>
    <circle cx="${left + w * 0.66}" cy="${navY + h * 0.03}" r="${w * 0.019}" fill="#777"/>
  `;
}

function homeCards(x, y, w) {
  return `
    <rect x="${x}" y="${y}" width="${w}" height="${w * 0.36}" rx="${w * 0.06}" fill="#111"/>
    <text x="${x + w * 0.06}" y="${y + w * 0.12}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.052}" font-weight="800" fill="#fff">Copied text</text>
    <text x="${x + w * 0.06}" y="${y + w * 0.22}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.038}" font-weight="650" fill="#aaa">Paste on your Mac</text>
    <rect x="${x + w * 0.58}" y="${y + w * 0.22}" width="${w * 0.28}" height="${w * 0.085}" rx="${w * 0.04}" fill="#fff"/>
    <text x="${x + w * 0.72}" y="${y + w * 0.278}" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.034}" font-weight="800" fill="#111">Sent</text>
    <rect x="${x}" y="${y + w * 0.43}" width="${w}" height="${w * 0.27}" rx="${w * 0.055}" fill="#F0F0F0"/>
    <text x="${x + w * 0.06}" y="${y + w * 0.55}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.04}" font-weight="800" fill="#111">Screenshot synced</text>
  `;
}

function fileList(x, y, w, h) {
  const rows = ["Project.zip", "Photos", "Invoice.pdf"];
  return rows
    .map((row, i) => {
      const yy = y + i * (h * 0.32);
      return `
      <rect x="${x}" y="${yy}" width="${w}" height="${h * 0.25}" rx="${w * 0.035}" fill="${i === 0 ? "#111" : "#F0F0F0"}"/>
      <rect x="${x + w * 0.045}" y="${yy + h * 0.062}" width="${w * 0.1}" height="${h * 0.105}" rx="${w * 0.02}" fill="${i === 0 ? "#fff" : "#111"}"/>
      <text x="${x + w * 0.19}" y="${yy + h * 0.145}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.043}" font-weight="800" fill="${i === 0 ? "#fff" : "#111"}">${esc(row)}</text>`;
    })
    .join("");
}

function screenshotGrid(x, y, w, h) {
  let items = "";
  for (let i = 0; i < 6; i++) {
    const cx = x + (i % 2) * w * 0.52;
    const cy = y + Math.floor(i / 2) * h * 0.31;
    items += `<rect x="${cx}" y="${cy}" width="${w * 0.46}" height="${h * 0.25}" rx="${w * 0.035}" fill="${i % 3 === 0 ? "#111" : "#EAEAEA"}"/>
      <rect x="${cx + w * 0.04}" y="${cy + h * 0.05}" width="${w * 0.18}" height="${h * 0.035}" rx="${h * 0.012}" fill="${i % 3 === 0 ? "#fff" : "#111"}" opacity="0.9"/>
      <rect x="${cx + w * 0.04}" y="${cy + h * 0.11}" width="${w * 0.34}" height="${h * 0.025}" rx="${h * 0.01}" fill="${i % 3 === 0 ? "#aaa" : "#777"}"/>`;
  }
  return items;
}

function qrCard(x, y, w, h) {
  const q = Math.min(w * 0.56, h * 0.64);
  const qx = x + (w - q) / 2;
  const qy = y + h * 0.03;
  let blocks = "";
  const grid = [
    "1111110011011111",
    "1000010110010001",
    "1011011101010111",
    "1011010001010101",
    "1000010111010001",
    "1111111010111111",
    "0000000101000000",
    "1101110011010110",
    "0100101110101101",
    "1110010011010011",
    "0011110110110100",
    "1010011100101111",
    "1111110001110001",
    "1000010110011110",
    "1011011001101001",
    "1111110111011111",
  ];
  const cell = q / grid.length;
  for (let r = 0; r < grid.length; r++) {
    for (let c = 0; c < grid[r].length; c++) {
      if (grid[r][c] === "1") blocks += `<rect x="${qx + c * cell}" y="${qy + r * cell}" width="${cell * 0.92}" height="${cell * 0.92}" rx="${cell * 0.16}" fill="#111"/>`;
    }
  }
  return `
    <rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${w * 0.055}" fill="#F1F1F1"/>
    <rect x="${qx - cell}" y="${qy - cell}" width="${q + cell * 2}" height="${q + cell * 2}" rx="${w * 0.035}" fill="#fff"/>
    ${blocks}
    <text x="${x + w / 2}" y="${y + h * 0.88}" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.04}" font-weight="800" fill="#111">Scan once. Stay paired.</text>
  `;
}

function historyRows(x, y, w) {
  const rows = ["Text copied", "Image received", "Video sent", "Phone fully charged"];
  return rows
    .map((row, i) => {
      const yy = y + i * w * 0.17;
      return `
      <rect x="${x}" y="${yy}" width="${w}" height="${w * 0.12}" rx="${w * 0.035}" fill="${i % 2 ? "#F2F2F2" : "#111"}"/>
      <circle cx="${x + w * 0.07}" cy="${yy + w * 0.06}" r="${w * 0.025}" fill="${i % 2 ? "#111" : "#fff"}"/>
      <text x="${x + w * 0.14}" y="${yy + w * 0.078}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.038}" font-weight="800" fill="${i % 2 ? "#111" : "#fff"}">${esc(row)}</text>`;
    })
    .join("");
}

function macWindow(x, y, w, h, variant = "notch") {
  const title = {
    notch: "Screenshot from Pixel",
    files: "25 files selected",
    pair: "Pair with QR code",
    battery: "Phone fully charged",
    paste: "Clipboard ready",
  }[variant] || "Rayclip";
  return `
    <g>
      <rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${w * 0.035}" fill="#F8F8F8"/>
      <rect x="${x}" y="${y}" width="${w}" height="${h * 0.09}" rx="${w * 0.035}" fill="#F3F3F3"/>
      <circle cx="${x + w * 0.045}" cy="${y + h * 0.045}" r="${w * 0.011}" fill="#FF5F57"/>
      <circle cx="${x + w * 0.075}" cy="${y + h * 0.045}" r="${w * 0.011}" fill="#FFBD2E"/>
      <circle cx="${x + w * 0.105}" cy="${y + h * 0.045}" r="${w * 0.011}" fill="#28C840"/>
      <rect x="${x + w * 0.09}" y="${y + h * 0.2}" width="${w * 0.82}" height="${h * 0.48}" rx="${w * 0.045}" fill="#000"/>
      <circle cx="${x + w * 0.43}" cy="${y + h * 0.26}" r="${w * 0.008}" fill="${colors.success}"/>
      <text x="${x + w * 0.445}" y="${y + h * 0.272}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.026}" font-weight="800" fill="#fff">Paired with Pixel 9a</text>
      <text x="${x + w * 0.5}" y="${y + h * 0.39}" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.042}" font-weight="900" fill="#fff">${esc(title)}</text>
      ${macBody(x, y, w, h, variant)}
    </g>`;
}

function macBody(x, y, w, h, variant) {
  if (variant === "pair") {
    return `
      ${qrCard(x + w * 0.39, y + h * 0.43, w * 0.22, h * 0.2)}
      <rect x="${x + w * 0.41}" y="${y + h * 0.68}" width="${w * 0.18}" height="${h * 0.055}" rx="${h * 0.025}" fill="#fff"/>
      <text x="${x + w * 0.5}" y="${y + h * 0.716}" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.024}" font-weight="800" fill="#111">Pair</text>`;
  }
  if (variant === "files") {
    return `
      <rect x="${x + w * 0.37}" y="${y + h * 0.45}" width="${w * 0.26}" height="${h * 0.16}" rx="${w * 0.02}" fill="#111" stroke="#2A2A2A" stroke-width="4"/>
      <text x="${x + w * 0.4}" y="${y + h * 0.51}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.03}" font-weight="900" fill="#fff">ZIP</text>
      <text x="${x + w * 0.4}" y="${y + h * 0.565}" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.024}" font-weight="750" fill="#aaa">Project files</text>
      <rect x="${x + w * 0.34}" y="${y + h * 0.66}" width="${w * 0.32}" height="${h * 0.014}" rx="${h * 0.007}" fill="#333"/>
      <rect x="${x + w * 0.34}" y="${y + h * 0.66}" width="${w * 0.22}" height="${h * 0.014}" rx="${h * 0.007}" fill="#fff"/>`;
  }
  if (variant === "battery") {
    return `
      <rect x="${x + w * 0.41}" y="${y + h * 0.47}" width="${w * 0.18}" height="${h * 0.08}" rx="${h * 0.018}" fill="#34C759"/>
      <rect x="${x + w * 0.592}" y="${y + h * 0.495}" width="${w * 0.014}" height="${h * 0.032}" rx="${h * 0.008}" fill="#34C759"/>
      <text x="${x + w * 0.5}" y="${y + h * 0.532}" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.035}" font-weight="900" fill="#000">100</text>`;
  }
  return `
    <rect x="${x + w * 0.42}" y="${y + h * 0.45}" width="${w * 0.16}" height="${h * 0.14}" rx="${w * 0.02}" fill="#151515" stroke="#2B2B2B" stroke-width="4"/>
    <text x="${x + w * 0.5}" y="${y + h * 0.53}" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.025}" font-weight="900" fill="#fff">IMG</text>
    <rect x="${x + w * 0.39}" y="${y + h * 0.65}" width="${w * 0.22}" height="${h * 0.06}" rx="${h * 0.025}" fill="#fff"/>
    <text x="${x + w * 0.5}" y="${y + h * 0.69}" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="${w * 0.025}" font-weight="850" fill="#111">Open</text>`;
}

function appleSlide({ index, headline, subline, variant = "notch", inverted = false }) {
  const w = 2880;
  const h = 1800;
  const fg = inverted ? colors.black : colors.white;
  const muted = inverted ? colors.dim : colors.muted;
  const svg = wrap(w, h, `
    ${bg(w, h, inverted)}
    ${icon(164, 130, 134)}
    ${textLines(["Rayclip"], 330, 210, { size: 58, weight: 850, fill: fg })}
    ${textLines(headline, 164, 430, { size: 96, weight: 900, fill: fg, lineHeight: 1.05 })}
    ${textLines([subline], 170, 705, { size: 38, weight: 700, fill: muted })}
    ${macWindow(1060, 430, 1580, 990, variant)}
  `);
  writeSvgAndPng(svg, out.apple, `0${index}-${slug(headline.join(" "))}`);
}

function googleSlide({ index, headline, subline, variant = "home", inverted = false }) {
  const w = 1080;
  const h = 1920;
  const fg = inverted ? colors.black : colors.white;
  const muted = inverted ? colors.dim : colors.muted;
  const svg = wrap(w, h, `
    ${bg(w, h, inverted)}
    ${textLines(headline, 86, 190, { size: 92, weight: 930, fill: fg, lineHeight: 1.02 })}
    ${textLines([subline], 90, 435, { size: 34, weight: 700, fill: muted })}
    ${phoneMock(265, 610, 550, 1075, variant, index % 2 === 0 ? -2 : 2)}
    ${icon(84, 1545, 96)}
    ${textLines(["Rayclip"], 206, 1610, { size: 42, weight: 850, fill: fg })}
  `);
  writeSvgAndPng(svg, out.google, `0${index}-${slug(headline.join(" "))}`);
}

function featureGraphic() {
  const w = 1024;
  const h = 500;
  const svg = wrap(w, h, `
    ${bg(w, h, false)}
    ${icon(74, 110, 132)}
    ${textLines(["Rayclip"], 232, 178, { size: 54, weight: 900 })}
    ${textLines(["Copy, send, paste", "across your devices."], 74, 310, { size: 58, weight: 930, lineHeight: 1.02 })}
    ${phoneMock(704, 78, 190, 365, "home", -5)}
    <rect x="620" y="190" width="240" height="118" rx="34" fill="#FFFFFF" opacity="0.96"/>
    <text x="740" y="264" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, Helvetica, Arial, sans-serif" font-size="34" font-weight="900" fill="#111">Paste ready</text>
  `);
  writeSvgAndPng(svg, out.feature, "rayclip-feature-graphic");
}

function wrap(w, h, body) {
  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">
  <defs>
    <linearGradient id="iconGrad" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#292929"/>
      <stop offset="0.55" stop-color="#050505"/>
      <stop offset="1" stop-color="#181818"/>
    </linearGradient>
    <filter id="softShadow" x="-20%" y="-20%" width="140%" height="140%">
      <feDropShadow dx="0" dy="18" stdDeviation="24" flood-color="#000" flood-opacity="0.28"/>
    </filter>
  </defs>
  ${body}
</svg>`;
}

function slug(value) {
  return value
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "")
    .slice(0, 46);
}

function writeSvgAndPng(svg, pngDir, base) {
  const svgPath = path.join(out.sources, `${base}.svg`);
  const pngPath = path.join(pngDir, `${base}.png`);
  fs.writeFileSync(svgPath, svg);
  execFileSync("magick", [svgPath, "-background", "white", "-alpha", "remove", "-alpha", "off", "PNG24:" + pngPath], {
    stdio: "inherit",
  });
}

const apple = [
  {
    index: 1,
    headline: ["Paste across", "phone and Mac."],
    subline: "Text clipboards arrive automatically.",
    variant: "paste",
  },
  {
    index: 2,
    headline: ["Drop files", "on the notch."],
    subline: "Send up to 25 files on the same Wi-Fi.",
    variant: "files",
    inverted: true,
  },
  {
    index: 3,
    headline: ["Screenshots show", "up instantly."],
    subline: "Open, copy, or save them from your Mac.",
    variant: "notch",
  },
  {
    index: 4,
    headline: ["Pair once", "with QR."],
    subline: "Private room. No account. No extra setup.",
    variant: "pair",
    inverted: true,
  },
  {
    index: 5,
    headline: ["Know when", "your phone is full."],
    subline: "Battery alerts appear right in the notch.",
    variant: "battery",
  },
];

const google = [
  {
    index: 1,
    headline: ["Copy on Android.", "Paste on Mac."],
    subline: "Text clipboards sync when you need them.",
    variant: "home",
  },
  {
    index: 2,
    headline: ["Share files", "without cables."],
    subline: "Send photos, videos, folders, and docs.",
    variant: "files",
    inverted: true,
  },
  {
    index: 3,
    headline: ["Screenshots", "follow you."],
    subline: "Capture on phone. Continue on Mac.",
    variant: "shots",
  },
  {
    index: 4,
    headline: ["Scan once.", "Stay paired."],
    subline: "QR pairing keeps setup quick and simple.",
    variant: "pair",
    inverted: true,
  },
  {
    index: 5,
    headline: ["Your transfers", "stay visible."],
    subline: "History keeps every send and receive easy to find.",
    variant: "history",
  },
  {
    index: 6,
    headline: ["Made for", "everyday flow."],
    subline: "Clipboard, screenshots, files, and alerts.",
    variant: "settings",
    inverted: true,
  },
];

for (const slide of apple) appleSlide(slide);
for (const slide of google) googleSlide(slide);
featureGraphic();

fs.writeFileSync(
  path.join(root, "README.md"),
  `# Rayclip Store Screenshots

Generated store screenshots for Rayclip.

## Folders

- \`apple/mac/2880x1800\` — Mac App Store screenshots.
- \`google/phone/1080x1920\` — Google Play phone screenshots.
- \`google/feature-graphic/1024x500\` — Google Play feature graphic.
- \`sources\` — source SVG files used to render the PNGs.

## Regenerate

\`\`\`bash
cd Store-Screenshots
node generate-store-screenshots.js
\`\`\`

The generator uses ImageMagick's \`magick\` command and exports 24-bit PNGs without alpha for Play Console compatibility.
`
);

console.log("Generated Rayclip store screenshots.");
