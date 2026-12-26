// The margin garden and content that arrives after load. The guide fetches
// its catalog after it is up, and the answer changes the page's height: the
// garden must wait for it (with a bound) and lay out once, one plant a side,
// not stack a second run under the first. Four cases: the catalog comes
// late, does not come at all (404), and hangs past the wait's bound, and the
// fonts, which the same wait covers, never come.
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

  // The page's clock stands still until the test moves it, so what happens
  // before and after the wait's bound does not depend on the machine's speed.
  const MOST_MS = 3000; // margins.js
  const garden = (p) => p.evaluate(() => !!document.querySelector(".flora-margins"));

  // The guide with its catalog answered as the case says, up to where the
  // garden waits for it: no time has passed on the page's clock.
  async function guide(name, route, { fonts = true } = {}) {
    const p = await browser.newPage({ viewport: { width: 1280, height: 800 } });
    p.on("pageerror", (e) => errors.push(`${name}: ${e}`));
    await p.clock.install({ time: 0 });
    await p.clock.pauseAt(1000);
    await p.route("**/bake/catalog.json", route);
    // A font that never comes holds back the load event.
    if (!fonts) await p.route(/\.(woff2?|otf|ttf)$/, () => { /* never answers */ });
    await p.goto(URL + "guide/", { waitUntil: fonts ? "load" : "domcontentloaded" });
    // The garden has started, and its own wait for the fonts is over.
    await p.waitForFunction(() => window.__floraMargins, null, { polling: 100, timeout: 30000 });
    if (fonts) await p.evaluate(() => document.fonts.ready.then(() => {}));
    return p;
  }

  // The plants once the page is as it will stay.
  async function plants(p) {
    await p.locator(".flora-margins canvas").first().waitFor({ state: "attached", timeout: 30000 });
    // A taller page reaches the garden through its ResizeObserver, and its
    // resize timer then adds plants: one of ours reports after it, and the
    // clock runs past the timer.
    await p.evaluate(() => new Promise((r) => new ResizeObserver(() => r()).observe(document.body)));
    await p.clock.runFor(1000);
    const runs = await p.evaluate(() => window.__floraMargins.state.runs);
    const listed = await p.locator("#g-reference ~ dl.ref").count();
    await p.close();
    return { runs, listed };
  }
  const oneASide = ({ runs }) => runs.length === 2 && runs.every((x) => x.y === 0);
  const shown = ({ runs }) => JSON.stringify(runs.map((x) => [x.mirror, x.y, x.h]));
  const arrived = (p) => p.waitForFunction(() => document.documentElement.dataset.floraContent !== "pending", null, { polling: 100, timeout: 30000 });

  // Late: the answer comes after the page was up, within the bound, and
  // grows the page.
  let answer;
  const held = new Promise((r) => { answer = r; });
  let p = await guide("late", async (route) => { await held; await route.continue(); });
  await p.clock.runFor(MOST_MS / 2);
  check(!(await garden(p)), "late: a garden before the catalog came");
  answer();
  await arrived(p);
  await p.clock.runFor(100);
  let r = await plants(p);
  check(oneASide(r), `late: plants ${shown(r)}`);
  check(r.listed > 0, "late: the catalog's list is not on the page");

  // Missing: a 404 leaves the guide's catalog out, and the page shorter.
  p = await guide("missing", (route) => route.fulfill({ status: 404, body: "" }));
  await arrived(p);
  await p.clock.runFor(100);
  r = await plants(p);
  check(oneASide(r), `missing: plants ${shown(r)}`);
  check(r.listed === 0, "missing: the catalog's list is on the page after a 404");

  // Hanging: no answer at all; the bound gives the page its garden anyway.
  p = await guide("hanging", () => { /* the fetch never answers */ });
  await p.clock.runFor(MOST_MS - 100);
  check(!(await garden(p)), "hanging: a garden before the bound");
  await p.clock.runFor(200);
  const bounded = await garden(p);
  check(bounded, "hanging: no garden past the bound");
  if (bounded) {
    r = await plants(p);
    check(oneASide(r), `hanging: plants ${shown(r)}`);
  }

  // No fonts: the content comes, the fonts hang; the same bound holds.
  p = await guide("fonts", (route) => route.continue(), { fonts: false });
  await arrived(p);
  await p.clock.runFor(MOST_MS - 100);
  check(await p.evaluate(() => document.fonts.status) === "loading", "fonts: no font is on its way, so the case shows nothing");
  check(!(await garden(p)), "fonts: a garden before the bound");
  await p.clock.runFor(200);
  check(await garden(p), "fonts: no garden past the bound");
  await p.close();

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
