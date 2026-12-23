// The margin garden and content that arrives after load. The guide fetches
// its catalog after it is up, and the answer changes the page's height: the
// garden must wait for it (with a bound) and lay out once, one plant a side,
// not stack a second run under the first. Three cases: the catalog comes
// late, does not come at all (404), and hangs past the wait's bound.
//
//   node site/tests/margins-late.mjs   (just test-site runs it)
import { spawn } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright-core";
import { fetchRead } from "./fetch-read.mjs";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const PORT = process.env.SITE_TEST_PORT_LATE || "4319";
// The site's base, as Vite resolved it: the preview serves each page only
// under it, as on GitHub Pages.
const { default: viteConfig } = await import("../vite.config.js");
const BASE = viteConfig.base.endsWith("/") ? viteConfig.base : viteConfig.base + "/";
const URL = `http://127.0.0.1:${PORT}${BASE}`;
let failures = 0;
const check = (ok, msg) => { if (!ok) { failures++; console.error("FAIL: " + msg); } };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const server = spawn("npx", ["vite", "preview", "--port", PORT, "--strictPort", "--host", "127.0.0.1"], { cwd: SITE, stdio: "ignore" });
let browser;
try {
  for (let i = 0; i < 100; i++) {
    try { if ((await fetchRead(URL)).ok) break; } catch { /* not up yet */ }
    await sleep(150);
  }
  browser = await chromium.launch({ channel: "chrome", headless: true, args: ["--use-angle=metal", "--enable-gpu", "--ignore-gpu-blocklist"] });
  const errors = [];

  // The guide with its catalog answered as the case says; returns its runs.
  async function guide(name, route) {
    const p = await browser.newPage({ viewport: { width: 1280, height: 800 } });
    p.on("pageerror", (e) => errors.push(`${name}: ${e}`));
    await p.route("**/bake/catalog.json", route);
    await p.goto(URL + "guide/");
    await p.locator(".flora-margins canvas").first().waitFor({ state: "attached", timeout: 30000 });
    // Past the wait's bound (3 s) with a second to spare: the garden is up
    // whatever the catalog did.
    await sleep(4500);
    const runs = (await p.evaluate(() => window.__floraMargins?.state ?? null))?.runs ?? [];
    const listed = await p.locator("#g-reference ~ dl.ref").count();
    await p.close();
    return { runs, listed };
  }

  // Late: the answer comes after the page was up, and grows it.
  let r = await guide("late", async (route) => { await sleep(1500); await route.continue(); });
  check(r.runs.length === 2 && r.runs.every((x) => x.y === 0), `late: plants ${JSON.stringify(r.runs.map((x) => [x.mirror, x.y, x.h]))}`);
  check(r.listed > 0, "late: the catalog's list is not on the page");

  // Missing: a 404 leaves the guide's catalog out, and the page shorter.
  r = await guide("missing", (route) => route.fulfill({ status: 404, body: "" }));
  check(r.runs.length === 2 && r.runs.every((x) => x.y === 0), `missing: plants ${JSON.stringify(r.runs.map((x) => [x.mirror, x.y, x.h]))}`);
  check(r.listed === 0, "missing: the catalog's list is on the page after a 404");

  // Hanging: no answer at all; the bound gives the page its garden anyway.
  r = await guide("hanging", () => { /* the fetch never answers */ });
  check(r.runs.length === 2 && r.runs.every((x) => x.y === 0), `hanging: plants ${JSON.stringify(r.runs.map((x) => [x.mirror, x.y, x.h]))}`);

  check(errors.length === 0, "page errors: " + errors.join("; "));
} finally {
  if (browser) await browser.close();
  server.kill();
}
if (failures) {
  console.error(`margins-late: ${failures} failure(s)`);
  process.exit(1);
}
console.log("margins-late: ok");
