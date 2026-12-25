// End-to-end check of the built site in headless Chrome: every page is
// served with its own link preview and links only to pages and assets that
// exist; the mixer starts the Lua generator, grows a page onto the canvas,
// grows it again when a weight changes and offers a \florasetup line that
// matches the controls; a colourway on the home page opens in the mixer;
// the ornaments page draws every kind.
//
//   just test-site      (bakes and builds first; needs Google Chrome)
//   SITE_URL=https://krissen.github.io/tikz-flora/ node site/tests/e2e.mjs
//                       (checks a deployed site instead of a local preview)
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright-core";
import { NUMERIC_FIELDS } from "../src/lib/state.js";
import { fetchRead } from "./fetch-read.mjs";
import { requestFailure } from "./request-failure.mjs";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const PORT = process.env.SITE_TEST_PORT || "4317";
// The site's base, as Vite resolved it (vite.config.js): the local preview
// is served under it, as on GitHub Pages. SITE_URL, when given, is the
// published site's own root (which carries the base itself).
const { default: viteConfig, SITE_ORIGIN } = await import("../vite.config.js");
const BASE = viteConfig.base.endsWith("/") ? viteConfig.base : viteConfig.base + "/";
// The site's published address, from the same origin and base the pages are
// filled from (vite.config.js).
const SITE_URL = SITE_ORIGIN + BASE;
const URL = process.env.SITE_URL ? (process.env.SITE_URL.endsWith("/") ? process.env.SITE_URL : process.env.SITE_URL + "/") : `http://127.0.0.1:${PORT}${BASE}`;
const PAGES = { home: "", mixer: "mixer/", ornaments: "ornaments/", guide: "guide/" };
const MIXER = URL + PAGES.mixer;
const ORNAMENTS = URL + PAGES.ornaments;

let failures = 0;
function check(cond, msg) {
  if (!cond) {
    failures++;
    console.error("FAIL: " + msg);
  }
}

// tests/test_scene_ops.lua holds every page's operators to scene-ops.json;
// flora's scene reader must know exactly that list.
{
  const ops = JSON.parse(readFileSync(join(SITE, "src/lib/scene-ops.json"), "utf8"));
  const { OPERATORS } = await import("@alpaca-software/web-flora");
  check(Array.isArray(OPERATORS), "flora's scene reader no longer exports OPERATORS");
  if (OPERATORS) check(JSON.stringify(OPERATORS) === JSON.stringify(ops), `flora reads ${JSON.stringify(OPERATORS)}; scene-ops.json lists ${JSON.stringify(ops)}`);
}

const server = process.env.SITE_URL ? null : spawn("npx", ["vite", "preview", "--port", PORT, "--strictPort", "--host", "127.0.0.1"], {
  cwd: SITE, stdio: ["ignore", "ignore", "pipe"],
});
let browser;
try {
  for (let i = 0; i < 100; i++) {
    try { if ((await fetchRead(URL)).ok) break; } catch { /* not up yet */ }
    await new Promise((r) => setTimeout(r, 150));
  }
  // The preview is served under the base, as on Pages: anything outside it
  // is a 404, so an address built without the base cannot pass unnoticed.
  if (!process.env.SITE_URL) {
    for (const outside of ["/img/og.jpg", "/mixer/", "/tikzflora.zip", "/bake/manifest.json"]) {
      const r = await fetchRead(new globalThis.URL(outside, URL));
      check(r.status === 404, `the preview serves ${outside} outside the base (${r.status})`);
    }
  }
  for (const path of ["tikzflora.zip", "media/grow.mp4", "media/grow.gif", "img/og.jpg", "img/page-1.jpg", "bake/manifest.json",
    "img/colourway-0.jpg", "img/colourway-1.jpg", "img/colourway-2.jpg", "img/flora-margin.png",
    "img/title-1.jpg", "img/title-4.jpg", "bake/catalog.json",
    ...["outline", "shaded", "engraved"].flatMap((st) => [0, 20, 40].flatMap((a) =>
      [11, 14].flatMap((p) => [`bake/spec-${p}-${st}-${a}.lua`, `bake/text-${p}-${st}-${a}.png`, `bake/letters-${p}-${st}-${a}.png`])))]) {
    const r = await fetchRead(URL + path);
    check(r.ok, `${path} is not served (${r.status})`);
  }
  // The GPU flags give headless Chrome hardware WebGL2, as browsers have.
  browser = await chromium.launch({ channel: "chrome", headless: true, args: ["--use-angle=metal", "--enable-gpu", "--ignore-gpu-blocklist"] });
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 }, permissions: ["clipboard-read", "clipboard-write"] });
  // Every page in the run fails the test on a page error, a console error,
  // a failed request or a response of 400 or more, so no 404 passes.
  const errors = [];
  const watched = new WeakSet();
  const watch = (p) => {
    if (watched.has(p)) return;
    watched.add(p);
    p.on("pageerror", (e) => errors.push(String(e)));
    p.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
    p.on("response", (r) => { if (r.status() >= 400) errors.push(`${r.status()}: ${r.url()}`); });
    p.on("requestfailed", (r) => { const why = requestFailure(r); if (why) errors.push(why); });
  };
  context.on("page", watch);
  const page = await context.newPage();
  watch(page);

  // Each page has its own title and link preview, marks itself in the nav,
  // and links only to things that are served. Every page's canonical, og:
  // and twitter: addresses name the page under the site's own address.
  const titles = new Set();
  const links = new Set();
  for (const [name, path] of Object.entries(PAGES)) {
    await page.goto(URL + path);
    const og = (k) => page.locator(`meta[property="og:${k}"]`).getAttribute("content");
    const pageURL = SITE_URL + path;
    check(await og("image") === SITE_URL + "img/og.jpg", `${name}: og:image is not the absolute preview URL`);
    check(await og("url") === pageURL, `${name}: og:url is ${await og("url")}`);
    const canonical = await page.locator('link[rel="canonical"]').getAttribute("href");
    check(canonical === pageURL, `${name}: canonical is ${canonical}, not ${pageURL}`);
    const twitter = await page.locator('meta[name="twitter:image"]').getAttribute("content");
    check(twitter === SITE_URL + "img/og.jpg", `${name}: twitter:image is ${twitter}`);
    check(!!(await og("description")), `${name}: no og:description`);
    titles.add(await page.title());
    const current = await page.locator('[aria-current="page"]').first().getAttribute("href");
    check(current === new globalThis.URL(URL).pathname + path, `${name}: the nav marks ${current} as current`);
    for (const href of await page.locator("a[href^='/']").evaluateAll((as) => as.map((a) => a.getAttribute("href")))) links.add(href.split("#")[0]);
  }
  check(titles.size === Object.keys(PAGES).length, `pages share titles: ${[...titles].join(" | ")}`);
  // Follow every internal link: page links are loaded, every other link
  // (the package, the video, the large pictures) is fetched.
  for (const href of links) {
    const u = new globalThis.URL(href, URL);
    if (u.pathname.endsWith("/")) {
      const r = await page.goto(u.href);
      check(!!r && r.ok(), `the link ${href} is not served (${r?.status()})`);
    } else {
      const r = await fetchRead(u);
      check(r.ok, `the link ${href} is not served (${r.status})`);
    }
  }
  // Every value the mixer's progress bar takes, as it takes it.
  await page.addInitScript(() => {
    window.__bar = [];
    new MutationObserver((ms) => {
      for (const m of ms) if (m.target.classList?.contains("bar")) window.__bar.push([m.target.getAttribute("aria-valuenow"), m.target.classList.contains("on")]);
    }).observe(document, { subtree: true, attributes: true, attributeFilter: ["aria-valuenow", "class"] });
  });
  await page.goto(MIXER);
  const code = () => page.locator(".controls pre code").textContent();
  const grown = async () => {
    await page.locator(".status", { hasText: "Growing" }).waitFor({ timeout: 10000 });
    await page.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
  };
  // Inked samples of the canvas, and how many of them are blue.
  const inked = () => page.evaluate(() => {
    const c = document.querySelector(".sheet canvas");
    const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
    let n = 0, blue = 0;
    for (let i = 0; i < d.length; i += 4 * 7) {
      if (d[i + 3] > 0 && d[i] + d[i + 1] + d[i + 2] < 600) {
        n++;
        if (d[i + 2] > d[i] + 40 && d[i + 2] > d[i + 1] + 15) blue++;
      }
    }
    return { n, blue: blue / Math.max(1, n) };
  });

  // The mixer starts on the first colourway: a full page with little blue.
  await page.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
  const first = await inked();
  check(first.n > 2000, `the first page shows too little flora (${first.n} inked samples)`);
  check(first.blue < 0.1, `the first colourway is ${(first.blue * 100).toFixed(0)}% blue`);
  check(/seed=11,/.test(await code()) && /colourway=ember\}$/.test(await code()), `the mixer does not start on the first colourway: ${await code()}`);

  // The progress bar follows the grow: many steps between 0 and 100, never
  // falling, then put away once the page is grown.
  await page.waitForFunction(() => !document.querySelector(".bar").classList.contains("on"), null, { timeout: 5000 }).catch(() => {});
  const bar = (await page.evaluate(() => window.__bar)).filter(([v]) => v !== null).map(([v]) => Number(v));
  const between = new Set(bar.filter((v) => v > 0 && v < 100));
  check(between.size >= 10, `the progress bar moved through only ${between.size} values: ${bar.join(" ")}`);
  check(bar.every((v, i) => i === 0 || v >= bar[i - 1] || v === 0), `the progress bar fell during a grow: ${bar.join(" ")}`);
  check(bar.at(-1) === 100, `the progress bar ends at ${bar.at(-1)}`);
  check(!(await page.locator(".bar").evaluate((b) => b.classList.contains("on"))), "the progress bar stays up after the grow");

  // flora's WebGL renderer (draw.js, the default) draws what pdf.js draws
  // from the same page's PDF, up to antialiasing: few sampled pixels differ
  // visibly. So does flora's 2D canvas renderer (?renderer=canvas2d).
  check(/\(WebGL\)/.test(await page.locator(".status").textContent()), `the mixer did not draw with WebGL: ${await page.locator(".status").textContent()}`);
  const pixels = (p, at = ".sheet canvas") => p.evaluate((at) => {
    const c = document.querySelector(at);
    const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
    // Each sample averages a 3 x 3 block over white paper, so a hairline
    // antialiased half a pixel differently does not count as a difference.
    const out = [];
    for (let y = 0; y + 3 <= c.height; y += 3) {
      for (let x = 0; x + 3 <= c.width; x += 3) {
        const sum = [0, 0, 0];
        for (let v = 0; v < 3; v++) {
          for (let u = 0; u < 3; u++) {
            const i = ((y + v) * c.width + x + u) * 4, a = d[i + 3] / 255;
            for (let k = 0; k < 3; k++) sum[k] += d[i + k] * a + 255 * (1 - a);
          }
        }
        out.push(...sum.map((v) => Math.round(v / 9)));
      }
    }
    return { w: Math.floor(c.width / 3), h: Math.floor(c.height / 3), px: out };
  }, at);
  // Samples that differ visibly between two pictures, of those inked.
  const compare = (a, b) => {
    const w = Math.min(a.w, b.w), h = Math.min(a.h, b.h);
    let differ = 0, ink = 0;
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const i = (y * a.w + x) * 3, j = (y * b.w + x) * 3;
        const d = Math.max(Math.abs(a.px[i] - b.px[j]), Math.abs(a.px[i + 1] - b.px[j + 1]), Math.abs(a.px[i + 2] - b.px[j + 2]));
        if (b.px[j] + b.px[j + 1] + b.px[j + 2] < 720) ink++;
        if (d > 48) differ++;
      }
    }
    return { differ, ink };
  };
  {
    const viaPdf = await context.newPage();
    await viaPdf.goto(MIXER + "?renderer=pdf");
    await viaPdf.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
    check(/pdf\.js/.test(await viaPdf.locator(".status").textContent()), "?renderer=pdf did not draw with pdf.js");
    const [a, b] = [await pixels(page), await pixels(viaPdf)];
    await viaPdf.close();
    const { differ, ink } = compare(a, b);
    console.log(`renderers: ${differ} of ${ink} inked samples differ (${((differ / Math.max(1, ink)) * 100).toFixed(2)}%), sizes ${a.w}x${a.h} / ${b.w}x${b.h}`);
    check(Math.abs(a.w - b.w) <= 1 && Math.abs(a.h - b.h) <= 1, `the renderers draw different sizes (${a.w}x${a.h}, ${b.w}x${b.h})`);
    check(ink > 2000 && differ < ink * 0.03, `WebGL and pdf.js differ at ${differ} of ${ink} inked samples`);

    const via2d = await context.newPage();
    await via2d.goto(MIXER + "?renderer=canvas2d");
    await via2d.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
    check(/\(2D canvas\)/.test(await via2d.locator(".status").textContent()), "?renderer=canvas2d did not draw with the 2D canvas");
    const c2 = await pixels(via2d);
    await via2d.close();
    const r2 = compare(c2, b);
    console.log(`2D canvas renderer: ${r2.differ} of ${r2.ink} inked samples differ from pdf.js`);
    check(r2.ink > 2000 && r2.differ < r2.ink * 0.03, `the 2D canvas and pdf.js differ at ${r2.differ} of ${r2.ink} inked samples`);

    // Gold is raster by default (the page above). The vector relief
    // (?gilt=vector) and the mirror look (?giltenv=mirror) also draw with
    // WebGL as pdf.js draws them. This page holds little gold, so the
    // gallery below checks that each one changes it.
    for (const [q, label] of [["?gilt=vector", "vector gilt"], ["?giltenv=mirror", "mirror gilt"]]) {
      const [alt, altPdf] = [await context.newPage(), await context.newPage()];
      await alt.goto(MIXER + q);
      await altPdf.goto(MIXER + q + "&renderer=pdf");
      for (const p of [alt, altPdf]) await p.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 240000 });
      console.log(`${label}: ${await alt.locator(".status").textContent()} / pdf.js: ${await altPdf.locator(".status").textContent()}`);
      const [c, d] = [await pixels(alt), await pixels(altPdf)];
      await alt.close();
      await altPdf.close();
      const r = compare(c, d);
      console.log(`${label} renderers: ${r.differ} of ${r.ink} inked samples differ`);
      check(r.ink > 2000 && r.differ < r.ink * 0.03, `with ${label}, WebGL and pdf.js differ at ${r.differ} of ${r.ink} inked samples`);
    }
  }

  // The mixer fills the screen, and scrolling the controls leaves the page
  // viewer where it is.
  const sheetTop = () => page.evaluate(() => document.querySelector(".sheet").getBoundingClientRect().top);
  check(await page.evaluate(() => document.documentElement.scrollHeight <= innerHeight + 1), "the mixer page scrolls as a whole");
  const top0 = await sheetTop();
  const scrollY0 = await page.evaluate(() => window.scrollY);
  await page.locator(".controls").hover();
  await page.mouse.wheel(0, 600);
  await page.waitForFunction(() => document.querySelector(".controls").scrollTop > 100, null, { timeout: 10000 }).catch(() => {});
  const scrolled = await page.evaluate(() => document.querySelector(".controls").scrollTop);
  check(scrolled > 100, `the controls did not scroll (${scrolled})`);
  check(Math.abs((await sheetTop()) - top0) < 1 && (await page.evaluate(() => window.scrollY)) === scrollY0,
    `scrolling the controls moved the page viewer (top ${top0} -> ${await sheetTop()}, scrollY ${scrollY0} -> ${await page.evaluate(() => window.scrollY)})`);

  // The original look is blue, and spinning has nothing to spin in it.
  await page.getByRole("button", { name: "Original blue" }).click();
  await grown();
  const original = await inked();
  check(original.blue > 0.3, `the original look is only ${(original.blue * 100).toFixed(0)}% blue; the measure is broken`);
  check(await page.getByRole("button", { name: "Spin random inks" }).count() === 0, "Spin random inks shows with no random part");

  // Zero weights (behind their disclosures) grow a sparser page, and the
  // line follows the controls.
  for (const summary of await page.locator(".controls summary").all()) await summary.click();
  const slider = (name) => page.locator(".controls details .row", { has: page.locator("span", { hasText: new RegExp(`^${name}$`) }) })
    .locator('input[type="range"]');
  for (const name of ["Leaves", "Baby's breath", "Forget-me-nots", "Sprays"]) await slider(name).fill("0");
  await grown();
  const second = await inked();
  check(second.n < original.n * 0.85, `zero weights did not thin the page (${original.n} -> ${second.n})`);
  const line = await code();
  check(/leaves=0/.test(line) && /gyps=0/.test(line), `setup line does not follow the controls: ${line}`);
  check(line.startsWith("\\florasetup{layout=left, seed="), `setup line has the wrong head: ${line}`);

  // Leaf shapes and bloom styles have their own weights, which reach the
  // line; so do the gilt's paint and look.
  for (const name of ["Feather leaves", "Acanthus leaves", "Lance leaves", "Fan blooms", "Round blooms"]) {
    check(await slider(name).count() === 1, `no ${name} slider`);
  }
  await slider("Acanthus leaves").fill("3");
  await slider("Fan blooms").fill("0");
  check(/acanthus=3/.test(await code()) && /fan=0/.test(await code()), `leaf and bloom weights not in the line: ${await code()}`);
  await page.locator("details.gilt").getByRole("button", { name: "Mirror" }).click();
  await slider("Horizon").fill("0.2");
  check(/giltenv=mirror, giltlook=\{horizon=0.2\}/.test(await code()), `gilt look not in the line: ${await code()}`);
  await page.locator("details.gilt").getByRole("button", { name: "vector", exact: true }).click();
  check(/gilt=vector/.test(await code()) && !/giltenv/.test(await code()), `vector gilt not in the line: ${await code()}`);
  await page.locator("details.gilt").getByRole("button", { name: "raster", exact: true }).click();
  await grown();

  // A dark backdrop regrows the page as light ink over a dark sheet, and
  // reaches the line and the copied document's page colour.
  await page.locator("details.backdrop").getByRole("button", { name: "Dark page" }).click();
  await grown();
  check(/backdrop=dark/.test(await code()), `the backdrop is not in the line: ${await code()}`);
  const night = await page.evaluate(() => {
    const sheet = document.querySelector(".sheet");
    const c = sheet.querySelector("canvas");
    const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
    let bright = 0, dark = 0;
    for (let i = 0; i < d.length; i += 4 * 7) {
      if (d[i + 3] < 128) continue;
      const sum = d[i] + d[i + 1] + d[i + 2];
      if (sum > 450) bright++;
      else if (sum < 150) dark++;
    }
    return { bright, dark, bg: getComputedStyle(sheet).backgroundColor };
  });
  check(night.bg !== "rgb(255, 255, 255)" && night.bright > 2000 && night.bright > night.dark * 3,
    `the dark backdrop does not paint light ink on a dark sheet (${JSON.stringify(night)})`);
  await page.locator("details.backdrop").getByRole("button", { name: "Light paper" }).click();
  await grown();
  check(!/backdrop/.test(await code()), `the light backdrop is still in the line: ${await code()}`);

  // A pattern fills the page instead of flora: it reaches the line with
  // only the settings that differ, and the picture changes; Flora again
  // clears it.
  // A pattern grows so fast the "Growing" status may pass unseen: wait out
  // the debounce, then for the finished status.
  const settled = async () => { await page.waitForTimeout(800); await page.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 }); };
  const sheetSum = () => page.evaluate(() => {
    const c = document.querySelector(".sheet canvas");
    const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
    let h = 0;
    for (let i = 0; i < d.length; i += 4 * 5) h = (h * 31 + d[i] + d[i + 1] * 3 + d[i + 3]) | 0;
    return h;
  });
  const floraSum = await sheetSum();
  // The pattern lives in the Geometry expression now.
  await page.getByRole("button", { name: "Geometry", exact: true }).click();
  const pat = page.locator("details.pattern");
  await pat.evaluate((d) => { d.open = true; });
  await pat.locator("select").selectOption("asanoha");
  await settled();
  check(/pattern=asanoha/.test(await code()) && !/edge=|outer=|scale=/.test(await code()), `the pattern is not alone in the line: ${await code()}`);
  check(await sheetSum() !== floraSum, "the pattern does not change the page");
  await pat.getByRole("button", { name: "cell", exact: true }).click();
  await pat.getByRole("button", { name: "margin", exact: true }).click();
  await pat.locator('[data-pattern-key="scale"] input[type="range"]').fill("1.5");
  await settled();
  check(/pattern=asanoha, edge=cell, outer=margin, scale=1.5/.test(await code()), `pattern keys not in the line: ${await code()}`);
  // The hero is a pattern key of its own: it reaches the line and the picture,
  // and "none" takes it out again.
  const noHero = await sheetSum();
  const hero = pat.locator('[data-pattern-key="hero"]');
  await hero.getByRole("button", { name: "rosette", exact: true }).click();
  await settled();
  check(/pattern=asanoha, edge=cell, hero=rosette, outer=margin, scale=1.5/.test(await code()), `hero is not in the line: ${await code()}`);
  check(await sheetSum() !== noHero, "the hero does not change the page");
  await hero.getByRole("button", { name: "none", exact: true }).click();
  await settled();
  check(!/hero=/.test(await code()) && await sheetSum() === noHero, `hero=none does not restore the page: ${await code()}`);
  await pat.locator("select").selectOption("japanese");
  await settled();
  check(/pattern=japanese, edge=cell/.test(await code()), `a group is not in the line: ${await code()}`);
  check(await pat.locator("select option[value='']").count() === 0, "the pattern pick still offers Flora");
  // Back to Flora for the panel's remaining controls.
  await page.getByRole("button", { name: "Flora", exact: true }).click();
  await settled();
  check(!/pattern=|edge=|outer=|scale=/.test(await code()), `flora still has pattern keys in the line: ${await code()}`);

  // A ?pattern= that names nothing is ignored: the mixer starts on flora.
  // (A page of its own, so the state above stays.)
  const fresh = await browser.newPage();
  const freshCode = () => fresh.locator(".controls pre code").textContent();
  await fresh.goto(MIXER + "?pattern=nonesuch");
  await fresh.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
  check(!/pattern/.test(await freshCode()) && await fresh.getByRole("button", { name: "Flora", exact: true }).getAttribute("aria-pressed") === "true", `an unknown ?pattern= does not open on Flora: ${await freshCode()}`);
  await fresh.goto(MIXER + "?expression=geometry");
  await fresh.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
  check(/pattern=kikko/.test(await freshCode()), `?expression=geometry with no pattern does not open on kikko: ${await freshCode()}`);
  await fresh.goto(MIXER + "?pattern=truchet");
  await fresh.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
  check(/pattern=truchet/.test(await freshCode()), `?pattern=truchet is not kept: ${await freshCode()}`);
  await fresh.goto(MIXER + "?pattern=asanoha&edge=cell&hero=rose&outer=margin&scale=1.5");
  await fresh.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
  check(/pattern=asanoha, edge=cell, hero=rose, outer=margin, scale=1.5/.test(await freshCode()), `?edge=, ?hero=, ?outer= and ?scale= are not kept: ${await freshCode()}`);
  await fresh.close();

  // An ornament weight reaches the setup line, and the page regrows.
  // (The section remounts closed on the way back to Flora.)
  await page.locator("details.ornaments").evaluate((d) => { d.open = true; });
  await page.locator(".controls details.ornaments .row", { hasText: "Crescent moon" }).locator('input[type="range"]').fill("5");
  await grown();
  check(/ornaments=\{[^}]*moon=5/.test(await code()), `the ornament weight is not in the setup line: ${await code()}`);

  // Randomise sets every part random; a hand-picked ink then survives a spin.
  await page.getByRole("button", { name: "Randomise all inks" }).click();
  await grown();
  check(/hero=random/.test(await code()) && /spin=1/.test(await code()), `randomise is not in the setup line: ${await code()}`);

  // The ink picker shows every ink as a swatch with a plain colour name; it
  // answers the keyboard, and a pick reaches the setup line.
  const leavesRow = page.locator(".controls .row", { has: page.locator(".cap", { hasText: /^Leaves$/ }) });
  const trigger = leavesRow.locator("button.current");
  await trigger.focus();
  await page.keyboard.press("Enter");
  const focused = () => page.evaluate(() => document.activeElement?.getAttribute("role") + ":" + document.activeElement?.textContent.trim().slice(0, 30));
  check(/^option:/.test(await focused()), `opening the picker did not focus an option (${await focused()})`);
  const at0 = await focused();
  await page.keyboard.press("ArrowDown");
  check(/^option:/.test(await focused()) && (await focused()) !== at0, "ArrowDown did not move to the next option");
  await page.keyboard.press("Escape");
  check(await leavesRow.locator("[role=listbox]").count() === 0, "Escape did not close the picker");
  check(await trigger.evaluate((el) => el === document.activeElement), "Escape did not return focus to the picker");
  await trigger.click();
  const inks = await leavesRow.locator(".inks [role=option]").evaluateAll((els) => els.map((el) => ({
    swatch: getComputedStyle(el.querySelector(".ramp")).backgroundImage,
    plain: el.querySelector(".text span").textContent,
  })));
  check(inks.length === 40, `the picker lists ${inks.length} inks, not 40`);
  const bad = inks.find((i) => !/gradient/.test(i.swatch) || !/^(deep |pale )?[a-z -]+$/.test(i.plain));
  check(!bad, `an ink lacks a swatch or a plain name: ${JSON.stringify(bad)}`);
  await leavesRow.locator(".inks [role=option]", { hasText: "momiji" }).click();
  await grown();
  check(/leaves=momiji/.test(await code()), `the picked ink is not in the setup line: ${await code()}`);
  check(/red/.test(await trigger.textContent()), "the picker does not name momiji's colour");
  await page.getByRole("button", { name: "Spin random inks" }).click();
  await grown();
  check(/leaves=momiji/.test(await code()) && /spin=2/.test(await code()), `spinning lost the hand-picked ink: ${await code()}`);

  // The complete document carries the settings and compiles as written.
  await page.getByRole("button", { name: "Copy complete document" }).click();
  const doc = await page.evaluate(() => navigator.clipboard.readText());
  check(doc.includes("\\documentclass") && doc.includes("\\usepackage{tikzflora}") && doc.includes(await code()),
    `the copied document lacks the package or the settings:\n${doc}`);

  // A picture on the home page opens in the viewer at the large copy's
  // resolution; a click zooms it to full size about the point clicked; the
  // arrow keys step through its group; Escape closes it; and the margin
  // garden takes none of it for page content, even laid out again under it.
  {
    const home = await browser.newPage({ viewport: { width: 1440, height: 900 } });
    await home.goto(URL);
    await home.waitForFunction(() => window.__floraMargins?.state?.sides?.length === 2, null, { timeout: 10000 }).catch(() => {});
    const sides = () => home.evaluate(() => JSON.stringify(window.__floraMargins?.state?.sides));
    const before = await sides();
    const strip = home.locator(".pages a.enlarge");
    check(await strip.count() === 7 && await home.locator("a.enlarge").count() === 7 + 4 + 4 + 1, `the home page's pictures do not all open the viewer (${await home.locator("a.enlarge").count()})`);
    await strip.nth(1).scrollIntoViewIfNeeded();
    await strip.nth(1).click();
    const img = home.locator("dialog.lightbox[open] img");
    await home.waitForFunction(() => { const i = document.querySelector("dialog.lightbox[open] img"); return i && i.src.endsWith("/img/large/page-2.jpg") && i.complete && i.naturalWidth > 0; }, null, { timeout: 15000 }).catch(() => {});
    const fit = await img.evaluate((i) => ({ src: i.src, natural: i.naturalWidth, w: i.getBoundingClientRect().width, h: i.getBoundingClientRect().height })).catch(() => null);
    check(fit && fit.src.endsWith("/img/large/page-2.jpg") && fit.natural >= 1800, `the viewer does not show the large copy: ${JSON.stringify(fit)}`);
    check(fit && fit.h <= 900 && fit.h > 600, `the viewer does not fit the page to the screen: ${JSON.stringify(fit)}`);
    const box = await img.boundingBox();
    const at = { x: box.x + box.width * 0.6, y: box.y + box.height * 0.35 };
    await home.mouse.click(at.x, at.y);
    await home.waitForTimeout(400);
    const z = await img.boundingBox();
    check(Math.abs(z.width - fit.natural) < 2, `a click does not zoom to full size (${z.width} px)`);
    check(Math.abs((at.x - z.x) / z.width - 0.6) < 0.02 && Math.abs((at.y - z.y) / z.height - 0.35) < 0.02, `the zoom does not keep the clicked point under the pointer (${JSON.stringify(z)})`);
    // A window resized while the viewer is open lays the garden out again,
    // and the viewer's caption and buttons near the edges are not content.
    await home.setViewportSize({ width: 1400, height: 900 });
    await home.waitForTimeout(1500);
    const open = await home.evaluate(() => window.__floraMargins?.state?.sides?.map((sd) => sd.m) ?? []);
    check(open.length === 2 && open.every((m) => m >= 110), `the open viewer is taken for page content: margins ${JSON.stringify(open)}`);
    await home.setViewportSize({ width: 1440, height: 900 });
    await home.waitForTimeout(1500);
    await home.keyboard.press("ArrowRight");
    await home.waitForFunction(() => document.querySelector("dialog.lightbox[open] img")?.src.includes("page-3.jpg"), null, { timeout: 5000 }).catch(() => {});
    check((await img.getAttribute("src")).includes("page-3.jpg"), `the right arrow does not step to the next page: ${await img.getAttribute("src")}`);
    await home.keyboard.press("Escape");
    check(await home.locator("dialog.lightbox[open]").count() === 0, "Escape does not close the viewer");
    check(await sides() === before, `the viewer changes the margin garden: ${before} -> ${await sides()}`);
    await home.close();
  }

  // Each layout button grows its own layout, whatever its baked page was
  // laid out as: the Title button's page is the example document's flank
  // title page, grown as a title crown (no plant down the left side), and
  // the Flank button's page grows one.
  {
    const leftInk = async (layout) => {
      const m = await browser.newPage({ viewport: { width: 1440, height: 900 } });
      await m.goto(`${MIXER}?layout=${layout}`);
      await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
      const ink = await m.evaluate(() => {
        const c = document.querySelector(".sheet canvas");
        const d = c.getContext("2d").getImageData(0, Math.round(c.height * 0.45), Math.round(c.width * 0.2), Math.round(c.height * 0.3)).data;
        let n = 0, k = 0;
        for (let i = 3; i < d.length; i += 16) { k++; if (d[i] > 40) n++; }
        return n / k;
      });
      await m.close();
      return ink;
    };
    const title = await leftInk("title"), flank = await leftInk("flank");
    check(title < 0.02, `the mixer's Title page grows down its left side (${title.toFixed(3)}): not a title crown`);
    check(flank > 0.05, `the mixer's Flank page has no plant up its left side (${flank.toFixed(3)})`);
  }

  // Beamer: the 16:9 pages at their own shape, the line only (no complete
  // document), and the theme's Growth section writing growth= to the line.
  {
    const m = await browser.newPage({ viewport: { width: 1440, height: 900 } });
    await m.goto(`${MIXER}?project=beamer&layout=perimeter`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    const box = await m.locator(".sheet").boundingBox();
    check(Math.abs(box.width / box.height - 16 / 9) < 0.02, `the beamer sheet is not 16:9 (${box.width}x${box.height})`);
    check(await m.getByRole("radio", { name: "Perimeter" }).isChecked(), "the beamer Perimeter layout is not chosen");
    // The stage rides with the layout: right puts the floated page in the
    // staged bake and stage=right in the line, at standard measures.
    await m.getByRole("button", { name: "Right", exact: true }).click();
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    check((await m.locator(".sheet img").getAttribute("src")).includes("text-23"), "stage right is not on the staged page");
    check(/stage=right/.test(await m.locator(".controls pre code").textContent()), "the line lacks stage=right");
    check(await m.getByRole("button", { name: "Copy complete document" }).count() === 0, "Beamer offers a complete document");
    await m.locator("details.growth summary").click();
    await m.getByRole("button", { name: "Timed", exact: true }).click();
    await m.waitForTimeout(800);
    const l = await m.locator(".controls pre code").textContent();
    check(l.includes("growth=timed") && l.includes("growth duration=") && l.includes("growth fps="), `the beamer line lacks growth: ${l}`);
    // The title layouts are offered on the title slide, at 16:9.
    await m.goto(`${MIXER}?project=beamer&layout=wreath`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    check(await m.getByRole("radio", { name: "Wreath" }).isChecked(), "the beamer Wreath layout is not chosen");
    check(await m.locator("legend", { hasText: /^Stage$/ }).count() === 0, "the stage buttons show on a title layout, where the stage does not apply");
    check((await m.locator(".sheet img").getAttribute("src")).includes("text-22"), "the beamer title layout is not on the title slide");
    await m.close();
  }

  // The band controls stand with the layout choice, before Colourway.
  {
    for (const q of ["?project=article&expression=flora&layout=perimeter", "?project=beamer&expression=geometry&pattern=kikko&layout=perimeter"]) {
      const m = await browser.newPage({ viewport: { width: 1400, height: 900 } });
      await m.goto(MIXER + q);
      await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
      const before = await m.evaluate(() => {
        const band = [...document.querySelectorAll(".row")].find((r) => r.textContent.includes("Perimeter width"));
        const head = document.getElementById("colourway-h");
        return !!(band && head && (band.compareDocumentPosition(head) & Node.DOCUMENT_POSITION_FOLLOWING));
      });
      check(before, `the band controls do not stand before Colourway on ${q}`);
      await m.close();
    }
  }

  // The sheet keeps the page's proportion in every window shape, for both
  // page kinds (it did not: the height stood while the width was capped).
  {
    const wins = [[1600, 900], [900, 900], [1200, 1700], [1400, 600], [390, 844]];
    for (const [w, h] of wins) {
      for (const [project, want] of [["article", 210 / 297], ["beamer", 16 / 9]]) {
        const m = await browser.newPage({ viewport: { width: w, height: h } });
        await m.goto(`${MIXER}?project=${project}`);
        await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
        const box = await m.locator(".sheet").boundingBox();
        const ratio = box.width / box.height;
        check(Math.abs(ratio / want - 1) < 0.01, `the ${project} sheet at ${w}x${h} is ${ratio.toFixed(3)}, want ${want.toFixed(3)}`);
        await m.close();
      }
    }
  }

  // Flora never carries a pattern and Geometry (with one chosen) always
  // does: the same page grown both ways differs, in both projects.
  {
    const grown = async (query) => {
      const m = await browser.newPage({ viewport: { width: 1400, height: 900 } });
      await m.goto(MIXER + query);
      await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
      const s = await m.evaluate(() => {
        const c = document.querySelector(".sheet canvas");
        const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
        let h = 0;
        for (let i = 0; i < d.length; i += 4 * 5) h = (h * 31 + d[i] + d[i + 1] * 3 + d[i + 3]) | 0;
        return h;
      });
      const line = await m.locator(".controls pre code").textContent();
      await m.close();
      return { s, line };
    };
    for (const project of ["article", "beamer"]) for (const layout of ["left", "perimeter"]) {
      const f = await grown(`?project=${project}&expression=flora&layout=${layout}`);
      const g = await grown(`?project=${project}&expression=geometry&pattern=kikko&layout=${layout}`);
      check(!/pattern=/.test(f.line), `flora ${project}/${layout} line carries a pattern: ${f.line}`);
      check(/pattern=kikko/.test(g.line), `geometry ${project}/${layout} line lacks the pattern: ${g.line}`);
      check(f.s !== g.s, `${project}/${layout}: flora and geometry grow the same page`);
    }
  }

  // The captured worker job is the page the line describes, through click
  // sequences forth and back: Geometry always paints a pattern (kikko the
  // first time, the remembered one after), Flora with a pattern retained
  // shows and paints flora, and a staged perimeter page paints its side
  // (hero reachable, band width gone), with the band width reaching the
  // painter.
  {
    const m = await browser.newPage({ viewport: { width: 1400, height: 900 } });
    await m.addInitScript(() => {
      window.__jobs = [];
      const Orig = window.Worker;
      window.Worker = class extends Orig {
        postMessage(msg, transfer) {
          try {
            if (msg && msg.kind === "render") {
              const { spec, page, px, ...rest } = msg;
              window.__jobs.push(JSON.parse(JSON.stringify(rest)));
            }
          } catch { /* the capture must never break the mixer */ }
          return super.postMessage(msg, transfer);
        }
      };
    });
    const lastJob = () => m.evaluate(() => window.__jobs.at(-1));
    const sheetSumOn = () => m.evaluate(() => {
      const c = document.querySelector(".sheet canvas");
      const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
      let h = 0;
      for (let i = 0; i < d.length; i += 4 * 5) h = (h * 31 + d[i] + d[i + 1] * 3 + d[i + 3]) | 0;
      return h;
    });
    const openAll = () => m.locator(".controls details").evaluateAll((ds) => ds.forEach((d) => { d.open = true; }));
    const codeOn = () => m.locator(".controls pre code").textContent();
    const settledOn = async () => { await m.waitForTimeout(800); await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 }); };
    await m.goto(`${MIXER}?project=article&expression=flora&layout=left`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    await openAll();
    await m.locator(".controls details .row", { has: m.locator("span", { hasText: /^Leaves$/ }) }).locator('input[type="range"]').fill("0");
    await settledOn();
    check(/mix=\{[^}]*leaves=0/.test(await codeOn()), `the flora weights are not in the line: ${await codeOn()}`);
    let job = await lastJob();
    check(job.pattern === "" && job.mix.leaves === 0, `the flora job does not carry the weights: ${JSON.stringify(job.pattern)}`);
    const floraSum = await sheetSumOn();
    await m.getByRole("button", { name: "Geometry", exact: true }).click();
    await settledOn();
    job = await lastJob();
    check(/^pattern=kikko/.test(job.pattern ?? ""), `geometry from flora does not paint kikko first: ${job.pattern}`);
    check(/pattern=kikko/.test(await codeOn()) && !/mix=\{/.test(await codeOn()), `geometry's line is not the pattern's: ${await codeOn()}`);
    check((await sheetSumOn()) !== floraSum, "geometry from flora did not repaint");
    check(await m.locator("details.pattern select").inputValue() === "kikko", "geometry's pattern pick is not kikko");
    check(await m.locator(".controls details .row", { has: m.locator("span", { hasText: /^Leaves$/ }) }).count() === 0,
      "geometry shows the flora shapes");
    await m.getByRole("button", { name: "Flora", exact: true }).click();
    await settledOn();
    job = await lastJob();
    check(job.pattern === "" && !/pattern=/.test(await codeOn()), `flora with a retained pattern paints or writes the pattern: ${job.pattern} / ${await codeOn()}`);
    check(/mix=\{[^}]*leaves=0/.test(await codeOn()), `flora with a retained pattern lost the flora weights: ${await codeOn()}`);
    await openAll();
    check(await m.locator(".controls h2", { hasText: /^Inks$/ }).count() === 1, "flora with a retained pattern hides the inks");
    check(await m.locator(".controls details .row", { has: m.locator("span", { hasText: /^Leaves$/ }) }).count() === 1,
      "flora with a retained pattern hides the shapes");
    await m.getByRole("button", { name: "Geometry", exact: true }).click();
    await settledOn();
    job = await lastJob();
    check(/^pattern=kikko/.test(job.pattern ?? "") && /pattern=kikko/.test(await codeOn())
      && await m.locator("details.pattern select").inputValue() === "kikko",
      `back to Geometry does not resume kikko: ${job.pattern} / ${await codeOn()}`);

    await m.goto(`${MIXER}?project=beamer&expression=geometry&pattern=kikko&hero=rosette&layout=perimeter`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    await openAll();
    const unstaged = await sheetSumOn();
    await m.getByRole("button", { name: "Right", exact: true }).click();
    await settledOn();
    job = await lastJob();
    check(job.layout === "right", `the staged job does not paint the side layout: ${job.layout}`);
    const stagedLine = await codeOn();
    check(/layout=perimeter/.test(stagedLine) && /stage=right/.test(stagedLine) && !/perimeterwidth/.test(stagedLine),
      `the staged line is not the theme layout plus stage: ${stagedLine}`);
    check(await m.locator('details.pattern [data-pattern-key="hero"]').count() === 1,
      "the hero control is missing on the staged (painted side) page");
    check(await m.locator(".controls .row", { hasText: "Perimeter width" }).count() === 0,
      "the perimeter width shows on the staged page it cannot affect");
    check((await sheetSumOn()) !== unstaged, "staging the perimeter page did not repaint it");

    await m.goto(`${MIXER}?project=article&expression=flora&layout=perimeter`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    // A first flora paint differs from later ones by antialiasing rounding
    // alone (measured: 254 pixels by at most 3/255, invisible), so the
    // comparison below is tolerant, not an exact checksum: a band the
    // worker dropped would still be caught, by exactly nothing changing.
    const widthCtl = m.locator(".controls .row", { hasText: "Perimeter width" }).locator('input[type="range"]');
    await widthCtl.fill("13");
    await settledOn();
    await widthCtl.fill("12");
    await settledOn();
    const narrow = await pixels(m);
    await widthCtl.fill("28");
    await settledOn();
    job = await lastJob();
    check(job.band.width === 28, `the job does not carry the band width: ${JSON.stringify(job.band)}`);
    check(/perimeterwidth=28/.test(await codeOn()), `the line does not carry the band width: ${await codeOn()}`);
    const widePixels = await pixels(m);
    const wide = compare(narrow, widePixels);
    check(wide.differ > wide.ink * 0.01, `the band width did not repaint the page (${wide.differ} of ${wide.ink} inked samples differ; the worker drops it)`);
    await m.getByRole("button", { name: "pinwheel", exact: true }).click();
    await settledOn();
    job = await lastJob();
    check(job.band.flora === "pinwheel", `the job does not carry the band flora: ${JSON.stringify(job.band)}`);
    check(/perimeterflora=pinwheel/.test(await codeOn()), `the line does not carry the band flora: ${await codeOn()}`);
    const pinwheeled = compare(widePixels, await pixels(m));
    check(pinwheeled.differ > pinwheeled.ink * 0.005, `the band flora did not repaint the page (${pinwheeled.differ} of ${pinwheeled.ink} inked samples differ; the worker drops it)`);
    await m.close();
  }

  // An untouched role's picker shows the ink the chosen colourway paints.
  {
    const catalog = JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8"));
    const m = await browser.newPage({ viewport: { width: 1400, height: 1700 } });
    await m.goto(`${MIXER}?project=article&expression=geometry&pattern=kikko&way=summer`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    const summer = catalog.colourways.find((c) => c.name === "summer").pattern;
    for (const role of catalog.pattern_roles) {
      const row = m.locator(".controls .row", { has: m.locator(".cap", { hasText: new RegExp(`^${role.label}$`) }) });
      const text = await row.locator("button.current").textContent();
      // The colourway's role ink (its :L:share stripped), or the engine's
      // default where the colourway sets none: core the paper, accent gold.
      const want = summer[role.key] ? summer[role.key].split(":")[0] : role.key === "core" ? "Paper" : "Gold";
      check(text.includes(want), `role ${role.key} picker shows "${text.trim()}", the colourway paints ${want}`);
    }
    // A role takes no random ink, its untouched choice is the colourway's
    // own, and the random buttons do nothing on a pattern page under a
    // named colourway, so none of them shows there.
    const firstRole = m.locator(".controls .row", { has: m.locator(".cap", { hasText: new RegExp(`^${catalog.pattern_roles[0].label}$`) }) });
    await firstRole.locator("button.current").click();
    check(await firstRole.locator("[role='option']", { hasText: "Random ink" }).count() === 0, "a pattern role offers a random ink");
    check(await firstRole.locator("[role='option']", { hasText: "Colourway's own" }).count() === 1, "a pattern role's untouched choice is not named for the colourway");
    check(await firstRole.locator("[role='option']", { hasText: /^Original$/ }).count() === 0, "a pattern role still says Original");
    await m.keyboard.press("Escape");
    check(await m.getByRole("button", { name: "Randomise all inks" }).count() === 0, "Randomise all inks shows where it cannot change the page");
    check(await m.getByRole("button", { name: "Spin random inks" }).count() === 0, "Spin random inks shows with nothing to spin");
    await m.close();
  }

  // ?way= together with ?patternpalette= keeps the link's roles, and a
  // link with an unknown role or ink opens on the colourway's own roles
  // instead of failing.
  {
    const m = await browser.newPage({ viewport: { width: 1400, height: 900 } });
    await m.goto(`${MIXER}?project=article&expression=geometry&pattern=kikko&way=ember&patternpalette=band=gold,core=paper`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    check(/patternpalette=\{band=gold, core=paper\}/.test(await m.locator(".controls pre code").textContent()),
      `?way= with ?patternpalette= lost the roles: ${await m.locator(".controls pre code").textContent()}`);
    await m.goto(`${MIXER}?project=article&expression=geometry&pattern=kikko&patternpalette=band=nonsense,foo=gold`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    check(!/patternpalette/.test(await m.locator(".controls pre code").textContent()),
      `an unknown role reached the line: ${await m.locator(".controls pre code").textContent()}`);
    await m.goto(`${MIXER}?project=article&expression=flora&layout=left&giltlook=bogus=1,grain=99`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    check(!/bogus|grain=99/.test(await m.locator(".controls pre code").textContent()),
      `an unknown giltlook key or value reached the line: ${await m.locator(".controls pre code").textContent()}`);
    await m.goto(`${MIXER}?project=article&expression=flora&layout=left&way=tsuki-mi`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    check(/colourway=tsuki-mi/.test(await m.locator(".controls pre code").textContent()),
      `?way= does not take every catalog colourway: ${await m.locator(".controls pre code").textContent()}`);
    check((await m.locator(".controls [data-way-name]").textContent()).includes("tsuki-mi"),
      "a link-only colourway is not named in the panel");
    await m.close();
  }

  // Every number field follows one bounds table (state.js
  // NUMERIC_FIELDS, from the theme's and engine's own rules): empty, 0,
  // negative, too large and (in whole-number fields) fractional entries
  // never reach the state, and leaving the field with invalid text
  // restores the value it held at focus. Field, line and captured job
  // say the same thing afterwards.
  {
    const m = await browser.newPage({ viewport: { width: 1400, height: 900 } });
    await m.addInitScript(() => {
      window.__jobs = [];
      const Orig = window.Worker;
      window.Worker = class extends Orig {
        postMessage(msg, transfer) {
          try {
            if (msg && msg.kind === "render") {
              const { spec, page, px, ...rest } = msg;
              window.__jobs.push(JSON.parse(JSON.stringify(rest)));
            }
          } catch { /* the capture must never break the mixer */ }
          return super.postMessage(msg, transfer);
        }
      };
    });
    await m.goto(`${MIXER}?project=beamer&expression=flora&layout=left`);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    await m.getByRole("button", { name: "Right", exact: true }).click();
    await m.locator("details.growth").evaluate((d) => { d.open = true; });
    await m.locator("details.growth").getByRole("button", { name: "Timed", exact: true }).click();
    await m.waitForTimeout(800);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
    const line = () => m.locator(".controls pre code").textContent();
    const lastJob = () => m.evaluate(() => window.__jobs.at(-1));
    const numInput = (label) => m.locator(".controls .row", { has: m.locator("span", { hasText: label }) }).locator('input[type="number"]');
    const badLine = /seed=(null|0|-)|stage (width|margin)=(null|0|-)|growth (duration|fps)=(null|0|-)|growth fps=\d+\.\d/;
    const FIELDS = [
      ["seed", "Seed", (v) => `seed=${v}`],
      ["stageWidth", "Stage width (mm)", (v) => `stage width=${v}mm`],
      ["stageMargin", "Stage margin (mm)", (v) => `stage margin=${v}mm`],
      ["growthDuration", "Duration (s)", (v) => `growth duration=${v}`],
      ["growthFps", "Frame rate (fps)", (v) => `growth fps=${v}`],
    ];
    for (const [field, label, lineFor] of FIELDS) {
      const t = NUMERIC_FIELDS[field];
      const input = numInput(label);
      check(await input.count() === 1, `${label}: not exactly one number input`);
      const shown = async () => Number(await input.inputValue());
      const startVal = field === "seed" ? 11 : field === "stageWidth" ? 62.4 : field === "stageMargin" ? 12 : field === "growthDuration" ? 8 : 20;
      await input.scrollIntoViewIfNeeded();
      // Typing past the table maximum restores the focus-time value.
      await input.click();
      await input.fill("");
      await input.pressSequentially(String(t.max * 10), { delay: 30 });
      await m.keyboard.press("Enter");
      await m.keyboard.press("Tab");
      check((await shown()) === startVal, `${label}: typing past the maximum left ${await input.inputValue()}, want its focus value ${startVal}`);
      check(!badLine.test(await line()), `${label}: typing past the maximum put a bad value on the line: ${await line()}`);
      if (field === "seed") { await m.waitForTimeout(900); await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 }); check((await lastJob()).seed === startVal, `seed: the job seed is ${(await lastJob()).seed}, want ${startVal}`); }
      // Empty, zero and negative revert to the focus value.
      for (const bad of ["", "0", "-5"]) {
        await input.click();
        await input.fill(bad);
        await m.keyboard.press("Tab");
        check((await shown()) === startVal, `${label} with "${bad}" shows ${await input.inputValue()}, want ${startVal}`);
        check(!badLine.test(await line()), `${label} with "${bad}" put a bad value on the line: ${await line()}`);
      }
      // A fraction in a whole-number field reverts; in a decimal field it applies.
      await input.click();
      await input.fill("12.5");
      await m.keyboard.press("Tab");
      if (t.integer) {
        check((await shown()) === startVal, `${label} with 12.5 shows ${await input.inputValue()}, want ${startVal}`);
        check(!/growth fps=12\.5|seed=12\.5/.test(await line()), `${label} with 12.5 wrote a fraction: ${await line()}`);
      } else {
        check((await shown()) === 12.5, `${label} with 12.5 shows ${await input.inputValue()}, want 12.5`);
        check((await line()).includes(lineFor("12.5")), `${label} with 12.5: the line lacks ${lineFor("12.5")}: ${await line()}`);
      }
      // Ordinary typing keeps working digit by digit.
      await input.click();
      await input.fill("");
      const target = field === "growthFps" ? "60" : field === "seed" ? "123" : field === "stageMargin" ? "35" : "45";
      await input.pressSequentially(target, { delay: 40 });
      await m.keyboard.press("Tab");
      check((await shown()) === Number(target), `${label} typed ${target} shows ${await input.inputValue()}, want ${target}`);
      check((await line()).includes(lineFor(target)), `${label} typed ${target} is not on the line: ${await line()}`);
      if (field === "seed") { await m.waitForTimeout(900); await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 }); check((await lastJob()).seed === Number(target), `seed typed ${target}: the job seed is ${(await lastJob()).seed}`); }
      // A value confirmed with Enter becomes the value an invalid next
      // entry falls back to (not the older focus value).
      const confirmed = field === "seed" ? "42" : field === "growthFps" ? "30" : field === "stageMargin" ? "20" : field === "growthDuration" ? "10" : "50";
      await input.click();
      await input.fill(confirmed);
      await m.keyboard.press("Enter");
      check((await shown()) === Number(confirmed), `${label} confirmed ${confirmed} with Enter shows ${await input.inputValue()}`);
      await input.fill(String(t.max * 10));
      await m.keyboard.press("Tab");
      check((await shown()) === Number(confirmed), `${label}: invalid entry after Enter-confirm shows ${await input.inputValue()}, want the confirmed ${confirmed}`);
      check((await line()).includes(lineFor(confirmed)), `${label}: the confirmed ${confirmed} is not on the line after the invalid entry: ${await line()}`);
      if (field === "seed") { await m.waitForTimeout(900); await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 }); check((await lastJob()).seed === Number(confirmed), `seed: the job seed is ${(await lastJob()).seed}, want the confirmed ${confirmed}`); }
    }
    await m.close();
  }

  // Every visible control carries a visible label, and no label or button
  // text carries an underscore: across projects, expressions and layouts.
  {
    const problems = async (query) => {
      const m = await browser.newPage({ viewport: { width: 1400, height: 1700 } });
      await m.goto(MIXER + query);
      await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
      if (query.includes("geometry")) await m.locator("details.pattern").evaluate((d) => { d.open = true; });
      const bad = await m.evaluate(() => {
        const out = [];
        const vis = (el) => !!(el.offsetParent || el.getClientRects().length);
        document.querySelectorAll('[role="group"], fieldset').forEach((g) => {
          if (!vis(g)) return;
          const lab = g.getAttribute("aria-labelledby") ? document.getElementById(g.getAttribute("aria-labelledby")) : null;
          const legend = g.querySelector(":scope > legend")?.textContent.trim();
          if (!(lab?.textContent.trim() || legend)) out.push(`group without a visible label: ${g.getAttribute("aria-label") ?? g.className}`);
        });
        document.querySelectorAll("button").forEach((b) => {
          if (vis(b) && b.textContent.includes("_")) out.push(`button text with underscore: ${b.textContent.trim()}`);
        });
        document.querySelectorAll("input, select").forEach((i) => {
          if (!vis(i)) return;
          const t = (i.closest(".row")?.querySelector(":scope > span")?.textContent ?? i.closest("label")?.textContent ?? "").trim();
          if (!t || t.includes("_")) out.push(`input without a readable label: "${t}"`);
        });
        document.querySelectorAll(".grouplabel, legend").forEach((el) => {
          if (vis(el) && el.textContent.includes("_")) out.push(`label with underscore: ${el.textContent.trim()}`);
        });
        return out;
      });
      await m.close();
      return bad.map((b) => `${query}: ${b}`);
    };
    let bad = [];
    for (const project of ["article", "beamer"])
      for (const [expression, extra] of [["flora", ""], ["geometry", "&pattern=kikko"]])
        for (const layout of ["left", "perimeter"])
          bad = bad.concat(await problems(`?project=${project}&expression=${expression}${extra}&layout=${layout}`));
    check(bad.length === 0, `controls without visible labels:\n${bad.join("\n")}`);
  }

  // The marked colourway is the one painted: at start, by ?way=, by click.
  {
    const m = await browser.newPage({ viewport: { width: 1400, height: 900 } });
    const go = async (query) => {
      await m.goto(MIXER + query);
      await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
      return {
        marked: (await m.locator(".ways button[aria-pressed='true']").first().textContent()).trim(),
        line: await m.locator(".controls pre code").textContent(),
      };
    };
    let r = await go("");
    check(r.marked.includes("Ember and moss") && /colourway=ember/.test(r.line), `at start: marked "${r.marked}", line ${r.line}`);
    r = await go("?way=ember");
    check(r.marked.includes("Ember and moss"), `?way=ember marks "${r.marked}"`);
    r = await go("?way=summer");
    check(r.marked.includes("Summer") && /colourway=summer/.test(r.line), `?way=summer: marked "${r.marked}"`);
    await m.getByRole("button", { name: "Winter" }).click();
    await m.waitForTimeout(800);
    await m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
    const marked = (await m.locator(".ways button[aria-pressed='true']").first().textContent()).trim();
    check(marked.includes("Winter") && /colourway=winter/.test(await m.locator(".controls pre code").textContent()),
      `after clicking Winter: marked "${marked}"`);
    await m.close();
  }

  // What is set is written to the URL, and a reload opens on it again,
  // without adding to the history.
  {
    const m = await browser.newPage({ viewport: { width: 1400, height: 900 } });
    const line = () => m.locator(".controls pre code").textContent();
    const ready = () => m.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 180000 });
    await m.goto(MIXER + "?renderer=canvas2d");
    await ready();
    const history = await m.evaluate(() => window.history.length);
    await m.getByRole("button", { name: "Beamer", exact: true }).click();
    await m.getByRole("button", { name: "Summer" }).click();
    await m.getByRole("radio", { name: "Perimeter" }).check({ force: true });
    await m.locator(".row", { hasText: "Perimeter width" }).locator("input").fill("20");
    await m.locator(".row", { hasText: /^Seed/ }).locator("input").fill("4711");
    await m.getByRole("button", { name: "Geometry", exact: true }).click();
    await m.locator("details.backdrop button", { hasText: "Dark page" }).evaluate((b) => b.click());
    await m.waitForURL(/backdrop=dark/);
    const [set, address] = [await line(), m.url()];
    for (const q of ["renderer=canvas2d", "project=beamer", "way=summer", "layout=perimeter", "perimeterwidth=20", "seed=4711", "pattern=kikko"])
      check(address.includes(q), `${q} is not in the URL: ${address}`);
    await m.reload();
    await ready();
    check(await line() === set && m.url() === address, `a reload lost the state: ${await line()} (${m.url()}), was ${set} (${address})`);
    check(await m.evaluate(() => window.history.length) === history, "writing the URL added to the history");
    // A change followed at once by a reload, and two close together followed
    // by leaving the page, are both kept, and only on the mixer's address.
    const picks = (names, then) => m.evaluate(async ([ns, to]) => {
      for (const n of ns) {
        [...document.querySelectorAll(".ways button")].find((b) => b.textContent.includes(n)).click();
        await Promise.resolve();
      }
      if (to) location.href = to; else location.reload();
    }, [names, then]);
    await m.waitForTimeout(600);
    await Promise.all([m.waitForEvent("load"), picks(["Winter"])]);
    await ready();
    check(m.url().includes("way=winter"), `a change before a reload is lost: ${m.url()}`);
    await m.waitForTimeout(600);
    await Promise.all([m.waitForURL(/guide/), picks(["Autumn", "Spring"], "../guide/")]);
    check(!m.url().includes("way="), `the change was written to another page: ${m.url()}`);
    await m.goBack();
    await ready();
    check(m.url().includes("way=spring"), `a change before leaving is lost: ${m.url()}`);
    await m.close();
  }

  // The home page shows the four seasons; one opens in the mixer, which
  // names it in the setup line, and one changed ink follows it there.
  await page.goto(URL);
  check(await page.locator(".ways figure").count() === 4, "the home plate does not show four seasons");
  await page.locator(".ways figure").nth(1).getByRole("link", { name: "Use these inks" }).click();
  await page.waitForURL(/\/mixer\/\?way=summer$/);
  await page.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
  check(/seed=83,/.test(await code()) && /colourway=summer\}$/.test(await code()), `summer did not load: ${await code()}`);
  check(await page.getByRole("button", { name: "Summer" }).getAttribute("aria-pressed") === "true", "the Summer button is not marked");
  const heroPick = page.locator(".controls .row", { has: page.locator(".cap", { hasText: /^Main flower$/ }) });
  await heroPick.locator("button.current").click();
  await heroPick.locator(".inks [role=option]", { hasText: "momiji" }).click();
  await grown();
  check(/colourway=summer, palette=\{hero=momiji\}/.test(await code()), `a changed ink is not written after the colourway: ${await code()}`);

  // The home page shows the four title pages; one opens its layout in the
  // mixer, which grows it and writes a lettered title page for it.
  await page.goto(URL);
  check(await page.locator(".titles figure").count() === 4, "the home page does not show four title pages");
  await page.locator(".titles figure").nth(1).getByRole("link", { name: "Try it" }).click();
  await page.waitForURL(/\/mixer\/\?layout=wreath$/);
  await page.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
  check((await code()).startsWith("\\florasetup{layout=wreath, seed="), `the wreath did not load: ${await code()}`);
  check(await page.getByRole("radio", { name: "Wreath" }).isChecked(), "the Wreath layout is not chosen");
  const wreath = await inked();
  check(wreath.n > original.n * 0.3, `the wreath page is nearly bare (${wreath.n} inked samples)`);
  await page.getByRole("button", { name: "Copy complete document" }).click();
  const titleDoc = await page.evaluate(() => navigator.clipboard.readText());
  check(titleDoc.includes("\\begin{floratitle}") && titleDoc.includes("\\floraletters") && titleDoc.includes("\\floraoff"),
    `the wreath's document is not a lettered title page:\n${titleDoc}`);
  // Its lettering's style, arch and ink: the baked page for that style and
  // arch is shown, the lettering is filled with the ink, and the document
  // letters the title so.
  await page.getByRole("button", { name: "outline", exact: true }).click();
  await page.getByRole("button", { name: "Strong arch" }).click();
  await page.locator(".controls .row:has(.chip) select").selectOption("kon-peki");
  await grown();
  check((await page.locator(".sheet img").getAttribute("src")).endsWith("/bake/text-12-outline-40.png"), "the outline, strong-arch page is not shown");
  const fill = await page.locator(".sheet .letters").evaluate((el) => [getComputedStyle(el).backgroundColor, getComputedStyle(el).maskImage]);
  check(fill[0] !== "rgb(0, 0, 0)" && fill[0].startsWith("rgb") && fill[1].includes("letters-12-outline-40.png"), `lettering not filled with the ink: ${fill}`);
  await page.getByRole("button", { name: "Copy complete document" }).click();
  const lettered = await page.evaluate(() => navigator.clipboard.readText());
  check(lettered.includes("\\floraletters[style=outline, arch=40, ink=kon-peki]"), `the document does not letter the title as chosen:\n${lettered}`);

  // The gallery opens on the flourishes, labelled, once it scrolls near;
  // the All tab draws every ornament kind.
  const sample = () => page.evaluate(() => {
    const c = document.querySelector(".plate canvas");
    const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
    let n = 0;
    for (let i = 0; i < d.length; i += 4 * 11) if (d[i + 3] > 0 && d[i] + d[i + 1] + d[i + 2] < 600) n++;
    const box = document.querySelector(".plate").getBoundingClientRect();
    const tags = [...document.querySelectorAll(".plate .tag")];
    const out = tags.filter((t) => { const r = t.getBoundingClientRect(); return r.left < box.left - 1 || r.top < box.top - 1; });
    return { n, tags: tags.length, out: out.map((t) => t.textContent.trim()), names: tags.map((t) => t.querySelector("code").textContent) };
  });
  await page.goto(ORNAMENTS);
  await page.locator("#gallery .count", { hasText: /\d+ kinds/ }).waitFor({ timeout: 120000 });
  const flourishes = await sample();
  check(flourishes.names.includes("copperplate") && flourishes.names.includes("rinceau") && !flourishes.names.includes("night"),
    `the flourish tab labels: ${flourishes.names.join(", ")}`);
  check(await page.locator("#gallery .about").textContent() !== "", "the flourish tab does not say what a flourish is");
  await page.locator("#gallery .tabs").getByRole("tab", { name: "All" }).click();
  await page.locator("#gallery .count", { hasText: new RegExp(`^(?!${flourishes.tags} kinds)\\d+ kinds`) }).waitFor({ timeout: 120000 });
  const plate = await sample();
  check(plate.n > 3000, `the gallery shows too little (${plate.n} inked samples)`);
  check(plate.tags >= 36 && plate.names.includes("cul_de_lampe") && plate.names.includes("night"), `the gallery labels ${plate.tags} kinds: ${plate.names.join(", ")}`);
  check(plate.out.length === 0, `gallery labels fall outside the sheet: ${plate.out.join("; ")}`);

  // The vector relief, the mirror look and a changed key of the look
  // (?giltlook=, as \florasetup's giltlook) each change the gallery's gold.
  const allKinds = async (p) => {
    await p.locator("#gallery").scrollIntoViewIfNeeded();
    await p.locator("#gallery .count", { hasText: /\d+ kinds/ }).waitFor({ timeout: 120000 });
    await p.locator("#gallery .tabs").getByRole("tab", { name: "All" }).click();
    await p.locator("#gallery .count", { hasText: `${plate.tags} kinds` }).waitFor({ timeout: 120000 });
    return pixels(p, ".plate canvas");
  };
  const gallery = await pixels(page, ".plate canvas");
  for (const [q, label] of [["?gilt=vector", "vector gilt"], ["?giltenv=mirror", "mirror gilt"], ["?giltlook=ground=0,sky=0.3", "darker gilt"]]) {
    const alt = await context.newPage();
    await alt.goto(ORNAMENTS + q);
    const { differ, ink } = compare(gallery, await allKinds(alt));
    await alt.close();
    console.log(`${label} gallery: ${differ} of ${ink} inked samples differ from the default`);
    check(differ > ink * 0.02, `${label} drew the same gallery as the default (${differ} of ${ink} samples differ)`);
  }

  // The site is watercolour on paper whatever the visitor's colour scheme:
  // a dark-scheme browser gets the same paper page, and the gallery's sheet
  // stays white.
  const paperBg = await page.evaluate(() => getComputedStyle(document.body).backgroundColor);
  await page.emulateMedia({ colorScheme: "dark" });
  const darkBg = await page.evaluate(() => getComputedStyle(document.body).backgroundColor);
  check(darkBg === paperBg, `a dark-scheme browser gets ${darkBg}, not the paper ${paperBg}`);
  const sheetBg = await page.evaluate(() => getComputedStyle(document.querySelector(".plate")).backgroundColor);
  check(sheetBg === "rgb(255, 255, 255)", `the gallery sheet is ${sheetBg} in a dark-scheme browser`);
  await page.emulateMedia({ colorScheme: "light" });

  // The guide's tables and its every-option list come from the package
  // (catalog.json): settings added since the guide was written are listed,
  // and so are the leaf shapes, gilt look keys and lettering styles.
  await page.goto(URL + PAGES.guide);
  await page.locator("#g-reference ~ dl.ref").first().waitFor();
  const guide = await page.locator("main").textContent();
  for (const word of ["giltlook", "cache", "feather", "acanthus", "horizon", "window_top", "engraved", "scrollwork", "kon-peki", "cul_de_lampe", "asanoha", "penrose_rhombs", "dissolve"]) {
    check(guide.includes(word), `the guide does not list ${word}`);
  }

  // Phones: no page scrolls sideways, and the mixer's page stays in view
  // while the inks are chosen.
  const phone = await browser.newPage({ viewport: { width: 390, height: 844 } });
  watch(phone);
  for (const [name, path] of Object.entries(PAGES)) {
    await phone.goto(URL + path);
    const wide = await phone.evaluate(() => document.documentElement.scrollWidth);
    check(wide <= 390, `the ${name} page scrolls sideways on a phone (${wide}px)`);
  }
  await phone.goto(MIXER);
  await phone.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 });
  const heroRow = phone.locator(".controls .row", { has: phone.locator(".cap", { hasText: /^Main flower$/ }) });
  await heroRow.scrollIntoViewIfNeeded();
  await heroRow.locator("button.current").click();
  const sheet = await phone.evaluate(() => document.querySelector(".sheet").getBoundingClientRect().toJSON());
  check(sheet.top >= 0 && sheet.bottom <= 844 * 0.5, `the phone page is not kept in view (${JSON.stringify(sheet)})`);
  const panelBox = await heroRow.locator("[role=listbox]").boundingBox();
  check(panelBox && panelBox.width >= 300, "the phone picker does not open across the controls");
  await phone.close();
  check(errors.length === 0, "page errors: " + errors.join("; "));
} finally {
  if (browser) await browser.close();
  server?.kill();
}
if (failures) {
  console.error(`site: ${failures} failure(s)`);
  process.exit(1);
}
console.log("site: ok");
