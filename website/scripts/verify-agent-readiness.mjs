import { spawn } from "node:child_process";

const PORT = 3137;
const BASE_URL = `http://127.0.0.1:${PORT}`;

function assert(condition, message) {
  if (!condition) {
    throw new Error(message);
  }
}

function stripHtml(html) {
  return html
    .replace(/<script[\s\S]*?<\/script>/gi, " ")
    .replace(/<style[\s\S]*?<\/style>/gi, " ")
    .replace(/<[^>]+>/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

function extractHeadings(html) {
  const headings = [];
  const headingPattern = /<h([1-6])[^>]*>([\s\S]*?)<\/h\1>/gi;
  let match;

  while ((match = headingPattern.exec(html)) !== null) {
    headings.push({
      level: Number(match[1]),
      text: stripHtml(match[2]),
    });
  }

  return headings;
}

function waitForServer(process) {
  return new Promise((resolve, reject) => {
    const timeout = setTimeout(() => {
      reject(new Error("Timed out waiting for Next server"));
    }, 20_000);

    process.stdout.on("data", (chunk) => {
      const text = chunk.toString();
      if (text.includes("Ready")) {
        clearTimeout(timeout);
        resolve();
      }
    });

    process.on("exit", (code) => {
      clearTimeout(timeout);
      reject(new Error(`Next server exited before ready: ${code}`));
    });
  });
}

async function fetchText(path, options = {}) {
  const response = await fetch(`${BASE_URL}${path}`, options);
  const body = await response.text();
  return { response, body };
}

async function runChecks() {
  const markdownHome = await fetchText("/", {
    headers: { Accept: "text/markdown" },
  });
  assert(markdownHome.response.status === 200, "Homepage markdown should return 200");
  assert(
    markdownHome.response.headers.get("content-type")?.startsWith("text/markdown"),
    "Homepage markdown should use text/markdown content type"
  );
  assert(
    markdownHome.response.headers.get("vary")?.toLowerCase().includes("accept"),
    "Homepage markdown should vary on Accept"
  );
  assert(markdownHome.body.includes("# Rayclip"), "Homepage markdown should contain H1");
  assert(markdownHome.body.length > 500, "Homepage markdown should have useful body text");

  const htmlHome = await fetchText("/", {
    headers: { Accept: "text/html" },
  });
  assert(htmlHome.response.status === 200, "Homepage HTML should return 200");
  assert(htmlHome.body.includes("<h1"), "Homepage raw HTML should contain an H1");
  assert(
    stripHtml(htmlHome.body).length > 500,
    "Homepage raw HTML should expose 500+ text chars without JavaScript"
  );
  const headings = extractHeadings(htmlHome.body);
  assert(headings.length >= 8, "Homepage raw HTML should expose a useful heading outline");
  assert(headings[0]?.level === 1, "Homepage raw HTML should start its outline with an H1");
  assert(
    headings[0]?.text === "Rayclip",
    "Homepage raw HTML should use Rayclip as the first H1"
  );
  assert(
    headings.some((heading, index) => index > 0 && heading.level === 2),
    "Homepage raw HTML should include H2 sections after the H1"
  );
  assert(
    headings.some((heading, index) => index > 0 && heading.level === 3),
    "Homepage raw HTML should include H3 subsections after the H1"
  );
  assert(
    headings.findIndex((heading) => heading.level === 2) >
      headings.findIndex((heading) => heading.level === 1),
    "Homepage raw HTML should not put H2 headings before the H1"
  );
  assert(
    htmlHome.body.includes('type="application/ld+json"'),
    "Homepage should include JSON-LD"
  );
  assert(
    htmlHome.body.includes('rel="canonical"'),
    "Homepage should include canonical metadata"
  );
  assert(
    htmlHome.body.includes('property="og:image"'),
    "Homepage should include og:image metadata"
  );

  const missingHtml = await fetchText("/agent-readiness-missing-page", {
    headers: { Accept: "text/html" },
  });
  assert(missingHtml.response.status === 404, "Missing HTML route should return 404");
  assert(
    stripHtml(missingHtml.body).includes("sitemap") &&
      stripHtml(missingHtml.body).includes("llms.txt"),
    "Missing route should include recovery links"
  );

  const missingMarkdown = await fetchText("/agent-readiness-missing-page", {
    headers: { Accept: "text/markdown" },
  });
  assert(missingMarkdown.response.status === 404, "Missing markdown route should return 404");
  assert(
    missingMarkdown.response.headers.get("content-type")?.startsWith("text/markdown"),
    "Missing markdown route should use text/markdown content type"
  );
  assert(
    missingMarkdown.body.includes("Sitemap") && missingMarkdown.body.includes("Agent guide"),
    "Missing markdown route should include recovery map"
  );

  const unacceptable = await fetchText("/", {
    headers: { Accept: "application/json" },
  });
  assert(unacceptable.response.status === 406, "Unsupported page Accept should return 406");

  const sitemap = await fetchText("/sitemap.xml");
  assert(sitemap.response.status === 200, "Sitemap should return 200");
  for (const path of ["/", "/pricing", "/about", "/contact", "/privacy"]) {
    assert(
      sitemap.body.includes(`https://rayclip.app${path === "/" ? "/" : path}`),
      `Sitemap should include ${path}`
    );
  }

  const llms = await fetchText("/llms.txt");
  assert(llms.response.status === 200, "llms.txt should return 200");
  assert(llms.body.includes("## When to use Rayclip"), "llms.txt needs when-to-use guidance");
  assert(llms.body.includes("Do not fetch `https://rayclip.app/downloads/Rayclip.dmg`"), "llms.txt should warn agents away from the DMG binary");

  const robots = await fetchText("/robots.txt");
  assert(robots.response.status === 200, "robots.txt should return 200");
  assert(robots.body.includes("Disallow: /downloads/"), "robots.txt should disallow downloads");
  assert(robots.body.includes("Sitemap: https://rayclip.app/sitemap.xml"), "robots.txt should point to sitemap");

  for (const path of ["/about", "/contact", "/privacy"]) {
    const page = await fetchText(path, {
      headers: { Accept: "text/html" },
    });
    assert(page.response.status === 200, `${path} should return 200`);
    assert(stripHtml(page.body).length > 500, `${path} should have 500+ text chars`);
  }

  const dmg = await fetch(`${BASE_URL}/downloads/Rayclip.dmg`, { method: "HEAD" });
  assert(dmg.status === 200, "DMG should remain downloadable");
  assert(
    dmg.headers.get("x-robots-tag")?.includes("noindex"),
    "DMG should be marked noindex"
  );
  assert(
    dmg.headers.get("content-disposition")?.includes("attachment"),
    "DMG should be marked as an attachment"
  );
}

const server = spawn("npx", ["next", "start", "-p", String(PORT)], {
  cwd: new URL("..", import.meta.url),
  stdio: ["ignore", "pipe", "pipe"],
  env: { ...process.env, PORT: String(PORT) },
});

server.stderr.on("data", (chunk) => {
  process.stderr.write(chunk);
});

try {
  await waitForServer(server);
  await runChecks();
  console.log("Agent-readiness checks passed.");
} finally {
  server.kill("SIGTERM");
}
