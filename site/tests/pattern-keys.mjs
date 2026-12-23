// Every pattern key of the catalog (Settings.PATTERN, as catalog.pattern_keys)
// reaches all four places a mixer carries it: the control, the \florasetup
// line, the worker's spec and the URL's starting value. The keys come from
// the catalog, so a new pattern key that one of them leaves out fails here.
//
//   texlua tools/catalog.lua > build/catalog.json
//   node site/tests/pattern-keys.mjs build/catalog.json
//
// The first part is the line and the URL's reading, as functions; the second
// drives the built site (site/dist, so `npm run build` first; just test-site
// does) in Chrome: for each key a control exists, using it writes the key to
// the line and changes the sheet (so the worker passes it on), and ?key=value
// opens on it.
import { spawn, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { chromium } from "playwright-core";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { patternDefaults, patternParts, patternFromQuery, colourParts, documentFor, finishesFor, setupLine } from "../src/lib/setup.js";
import { effectiveState } from "../src/lib/state.js";
import { requestFailure } from "./request-failure.mjs";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
// The site's base, as Vite resolved it: the preview serves the mixer only
// under it, as on GitHub Pages.
const { default: viteConfig } = await import("../vite.config.js");
const BASE = viteConfig.base.endsWith("/") ? viteConfig.base : viteConfig.base + "/";
const catalog = JSON.parse(readFileSync(process.argv[2] ?? join(SITE, "public/bake/catalog.json"), "utf8"));
const meta = { catalog };
let failures = 0;
const check = (c, m) => { if (!c) { failures++; console.error("FAIL: " + m); } };

const pat = patternDefaults(meta);
check(pat.keys.length >= 4, `the catalog lists ${pat.keys.length} pattern keys`);
check(pat.keys.includes("hero"), "hero is not among the catalog's pattern keys");

for (const k of pat.keys) {
  const d = pat.defaults[k];
  check(d !== undefined, `${k}: no default`);
  check(pat.choices[k] || pat.range[k], `${k}: the catalog gives neither values nor a range`);
  // Control: a choice key lists values (its default among them), a range key a range.
  if (pat.choices[k]) check(pat.choices[k].includes(String(d)), `${k}: default ${d} is not among ${pat.choices[k]}`);
  // Setup line: a value that differs is written, the default is not.
  const others = pat.choices[k] ? pat.choices[k].filter((v) => v !== String(d)) : [pat.range[k][0] === d ? pat.range[k][1] : pat.range[k][0]];
  for (const v of others) {
    const line = patternParts({ name: "rosette_lattice", [k]: v }, meta);
    check(line.includes(`${k}=${v}`), `${k}=${v} is not in the setup line: ${line}`);
    // URL: ?key=value opens on it.
    const st = patternFromQuery(new URLSearchParams(`pattern=rosette_lattice&${k}=${v}`), meta);
    check(String(st[k]) === String(v), `?${k}=${v} is not kept: ${JSON.stringify(st)}`);
  }
  check(!patternParts({ name: "rosette_lattice", [k]: d }, meta).some((p) => p.startsWith(k + "=")), `${k}: the default is written to the line`);
  check(patternFromQuery(new URLSearchParams(`${k}=nonesuch`), meta)[k] === d, `?${k}=nonesuch is not ignored`);
}
check(patternParts({ name: "", hero: "rose" }, meta).length === 0, "flora has pattern keys");
// Roles from the URL: known roles with known inks are kept, the rest
// (an unknown role, an unknown ink, a random role) are skipped.
{
  const st = patternFromQuery(new URLSearchParams("pattern=kikko&patternpalette=band=gold,core=paper,fielda=nonsense,foo=gold,ground=random"), meta);
  check(st.roles.band === "gold" && st.roles.core === "paper" && Object.keys(st.roles).length === 2,
    `the URL's roles are not kept selectively: ${JSON.stringify(st.roles)}`);
}

// Values a pattern takes of its own: ends=bleed on celtic_knot and
// finish=lacquer on asanoha reach the line and the URL like any value.
for (const [name, k, v] of [["celtic_knot", "ends", "bleed"], ["asanoha", "finish", "lacquer"]]) {
  check(pat.choices[k]?.includes(v), `${k} does not offer ${v}`);
  check(patternParts({ name, [k]: v }, meta).includes(`${k}=${v}`), `${name}: ${k}=${v} is not in the setup line`);
  check(String(patternFromQuery(new URLSearchParams(`pattern=${name}&${k}=${v}`), meta)[k]) === v, `${name}: ?${k}=${v} is not kept`);
}
// The mixer offers lacquer only where every pattern the name can pick takes
// it (the catalog's finishes, and the mixer's own filter): on sikku_kolam
// and asanoha, not on rosette_lattice or a pattern without a ground, and
// not on a group with a member that does not take it.
{
  const fin = pat.choices.finish;
  const takes = (name) => finishesFor(name, fin, meta).includes("lacquer");
  check(takes("sikku_kolam") && takes("asanoha"), "lacquer is not offered on sikku_kolam and asanoha");
  for (const name of ["rosette_lattice", "kikko", "celtic_knot", "khatam"]) check(!takes(name), `lacquer is offered on ${name}`);
  check(!takes("japanese"), "lacquer is offered on a group with a member that does not take it");
  const lacquered = catalog.patterns.filter((p) => (p.finishes ?? []).includes("lacquer")).map((p) => p.name).sort();
  check(JSON.stringify(lacquered) === JSON.stringify(["asanoha", "sikku_kolam"]), `the catalog gives lacquer to ${lacquered}`);
  check(JSON.stringify(finishesFor("", fin, meta)) === JSON.stringify(fin), "with no pattern every finish is not listed");
}

// The colour parts the worker parses for its preview (settings.lua's
// pattern_preview) are the setup line's: the colourway chosen is state and is
// named even when an ink or a role is changed, with only the differences
// after it; original names none, only its roles' differences. A role left
// alone takes the colourway's own. tests/test_pattern_colourways.lua holds
// that those parts paint the roles the document paints. The meta is the
// worker's: every colourway with inks of its own.
{
  const cmeta = {
    parts: catalog.parts.map((p) => [p.key, p.default]),
    colourways: Object.fromEntries(catalog.colourways.filter((c) => Object.keys(c.inks).length).map((c) => [c.name, c.inks])),
    catalog,
  };
  const defaults = Object.fromEntries(cmeta.parts);
  const use = (name) => ({ ...defaults, ...cmeta.colourways[name] });
  const names = Object.keys(cmeta.colourways);
  check(names.length >= 9, `the worker's meta lists ${names.length} colourways`);
  let cells = 0;
  for (const name of names) {
    const other = names.find((n) => n !== name);
    for (const before of [defaults, { ...defaults, hero: "hoteison" }, use(other)]) {
      cells++;
      const got = colourParts({ ...before, ...cmeta.colourways[name] }, cmeta, name).join(", ");
      check(got === `colourway=${name}`, `${name} chosen in the mixer gives the colour parts "${got}"`);
    }
    const edited = colourParts({ ...use(name), hero: "hoteison" }, cmeta, name).join(", ");
    check(edited === `colourway=${name}, palette={hero=hoteison}`, `${name} with its hero changed gives "${edited}"`);
    const roled = colourParts(use(name), cmeta, name, { band: "gold" }).join(", ");
    check(roled === `colourway=${name}, patternpalette={band=gold}`, `${name} with a role changed gives "${roled}"`);
  }
  check(colourParts(defaults, cmeta, "original").length === 0, "the package's own look names a colourway");
  check(colourParts(defaults, cmeta, "original", { band: "gold" }).join(", ") === "patternpalette={band=gold}",
    "original with a role changed does not give only patternpalette");
  console.log(`colour parts: ${cells} cells`);
}

// The two whole documents the mixer copies out (Article and Book) compile
// beside the package, as a user's would (Beamer copies only the line).
{
  const dir = join(SITE, "../build/site-docs-check");
  mkdirSync(dir, { recursive: true });
  const line = "\\florasetup{layout=left, seed=3}";
  for (const project of ["article", "book"]) {
    writeFileSync(join(dir, `${project}.tex`), documentFor(line, "left", {}, undefined, project));
    const r = spawnSync("lualatex", ["-interaction=nonstopmode", "-halt-on-error", "-output-directory", dir, "-jobname", project, join(dir, `${project}.tex`)],
      { cwd: join(SITE, ".."), env: { ...process.env, TEXINPUTS: "./tex//:" }, encoding: "utf8", timeout: 240000 });
    check(r.status === 0, `the ${project} document does not compile: ${(r.stdout ?? "").slice(-600)}${(r.stderr ?? "").slice(-300)}`);
  }
  console.log("documents: article and book compile");
}

// The theme's stage, over project x stage x measures: written only for
// Beamer, only off-standard measures, and readable by the theme's own key
// definitions (beamer-floral.lua, read-only).
{
  const dir = join(SITE, "../build/site-docs-check");
  mkdirSync(dir, { recursive: true });
  const smeta = {
    kinds: [["density", "", "", 1]], ornaments: [], parts: [["hero", "gold"]], colourways: { original: {} },
    catalog: { gilt: { default: "raster", env: "studio" }, colourways: [] },
  };
  const base = { layout: "left", seed: 3, mix: { density: 1 }, palette: { hero: "gold" }, spin: 0, gilt: "raster", giltenv: "studio", giltlook: {}, backdrop: "light", pattern: {}, way: "original" };
  const cases = [
    ["article", "right", 80, 20, ""],
    ["beamer", "off", 80, 20, ""],
    ["beamer", "right", 62.4, 12, "stage=right"],
    ["beamer", "left", 80, 10, "stage=left, stage width=80mm, stage margin=10mm"],
    // An emptied measure (null, 0, negative, empty) writes nothing.
    ["beamer", "right", null, 0, "stage=right"],
    ["beamer", "left", "", -3, "stage=left"],
  ];
  const lines = [];
  for (const [project, mode, width, margin, want] of cases) {
    const line = setupLine(effectiveState({ ...base, project, expression: "flora", stage: { mode, width, margin } }, smeta), smeta);
    check(want ? line.includes(want) : !line.includes("stage"), `${project}/${mode}/${width}/${margin} gives "${line}", want ${want || "no stage"}`);
    check(!/stage (width|margin)=(null|0|-)/.test(line), `${project}/${mode}/${width}/${margin} wrote a bad measure: ${line}`);
    lines.push(line);
  }
  // Growth's duration and fps follow the same rule.
  for (const [duration, fps, wantDur, wantFps] of [
    [null, null, false, false], [0, -2, false, false], ["", 0, false, false],
    [9, 25, true, true], [8, 0, true, false],
  ]) {
    const line = setupLine(effectiveState({ ...base, project: "beamer", expression: "flora", growth: { mode: "timed", duration, fps } }, smeta), smeta);
    check(line.includes("growth duration=") === wantDur && line.includes("growth fps=") === wantFps,
      `growth ${duration}/${fps} gives "${line}"`);
  }
  // The theme's own parser takes the stage lines (its definitions loaded
  // over this repo's engine settings, as the theme loads them).
  const homedir = process.env.HOME ?? "";
  const themeDir = process.env.BEAMER_FLORAL_DIR ?? join(homedir, "dev/beamer-floral");
  const themeFile = join(themeDir, "beamer-floral.lua");
  check(existsSync(themeFile), `the beamer-floral theme is not at ${themeFile} (BEAMER_FLORAL_DIR)`);
  if (existsSync(themeFile)) {
    const script = join(dir, "stage_parse.lua");
    writeFileSync(script, `
package.path = ${JSON.stringify(themeDir + "/?.lua;")} .. "./lua/?.lua;" .. package.path
dofile(${JSON.stringify(themeFile)})
local Settings = require("flora.settings")
for _, inner in ipairs(arg) do
  local ok, st = pcall(Settings.parse, inner)
  if not ok then io.stderr:write("parse failed: " .. tostring(st) .. "\\n"); os.exit(1) end
end
print("stage lines parse in the theme")
`);
    const inners = lines.map((l) => l.replace(/^\\florasetup\{/, "").replace(/\}$/, ""));
    const r = spawnSync("texlua", [script, ...inners], { cwd: join(SITE, ".."), encoding: "utf8", timeout: 120000 });
    check(r.status === 0, `the theme's parser refuses a stage line: ${(r.stdout ?? "").slice(-300)}${(r.stderr ?? "").slice(-300)}`);
  }
  console.log("stage: project x stage x measures, theme parses the lines");
}

// The built mixer: every catalog key has a control; a non-default value
// reaches the line and changes the picture; the URL opens on it. The page
// is rosette_lattice, which has fields, a ground and straps, so that every
// key (saturation, ground and bands among them) changes what it paints;
// the star patterns' own keys are tried on the star pattern they belong to.
const PAGE = { starfill: "khatam", gapfill: "khatam", alternate: "hexagram_lattice", ends: "celtic_knot", panels: "sikku_kolam", glint: "kikko", joint: "cosmatesque", cellcolour: "cosmatesque" };
// The value each key is tried with where its first value after the default
// is what auto already gives on that page (ground=off on light paper,
// ends=closed, panels=on and the star patterns' own choices).
const VALUE = { ground: "panel", ends: "bleed", panels: "off", joint: "flush", cellcolour: "single", starfill: "split", gapfill: "paper", alternate: "rows" };
// What else the page needs for the key to show: herogilding gilds the hero's
// lines, and no hero is on the page unless one is asked for. Cellcolour
// shows only at half cell size: at scale 1 the cosmatesque cells on the
// baked page each show every colour already, so single, varied and auto
// (the pattern's varied) paint the same page there; at scale 0.5 the
// smallest cells show one colour and single lays them all in it.
// No VALUE below may be the key's default (auto for most): a default
// value cannot show an effect, and the browser loop asserts the change.
const QUERY = { herogilding: "hero=guilloche", cellcolour: "scale=0.5" };
for (const [k, v] of Object.entries(VALUE))
  check(String(v) !== String(pat.defaults[k]), `${k}=${v} is the default (${pat.defaults[k]}), so it cannot show an effect`);
if (!existsSync(join(SITE, "dist/mixer/index.html"))) check(false, "site/dist is not built (npm run build in site/)");
else {
  const PORT = process.env.PATTERN_KEYS_PORT || "4318";
  const base = `http://127.0.0.1:${PORT}${BASE}mixer/`;
  const server = spawn("npx", ["vite", "preview", "--port", PORT, "--strictPort", "--host", "127.0.0.1"], { cwd: SITE, stdio: "ignore" });
  let browser;
  try {
    await new Promise((r) => setTimeout(r, 3000));
    browser = await chromium.launch({ channel: "chrome", headless: true, args: ["--use-angle=metal", "--enable-gpu", "--ignore-gpu-blocklist"] });
    const sum = (page) => page.evaluate(() => {
      const c = document.querySelector(".sheet canvas");
      const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
      let h = 0;
      for (let i = 0; i < d.length; i += 4 * 5) h = (h * 31 + d[i] + d[i + 1] * 3 + d[i + 3]) | 0;
      return h;
    });
    const settled = async (page) => { await page.waitForTimeout(800); await page.locator(".status", { hasText: "Grown in" }).waitFor({ timeout: 120000 }); };
    // A page error, a console error, a failed request or a 4xx/5xx response
    // fails the test, so no 404 passes here either.
    const watch = (p) => {
      p.on("pageerror", (e) => check(false, `page error: ${e}`));
      p.on("console", (m) => { if (m.type() === "error") check(false, `console error: ${m.text()}`); });
      p.on("response", (r) => { if (r.status() >= 400) check(false, `${r.status()}: ${r.url()}`); });
      p.on("requestfailed", (r) => { const why = requestFailure(r); check(!why, why); });
    };
    const page = await browser.newPage({ viewport: { width: 1500, height: 1000 } });
    watch(page);
    const code = () => page.locator(".controls pre code").textContent();
    let shown = "", before = 0;
    for (const k of pat.keys) {
      const name = PAGE[k] || "rosette_lattice";
      const pageURL = `?layout=left&pattern=${name}${QUERY[k] ? "&" + QUERY[k] : ""}`;
      if (pageURL !== shown) {
        await page.goto(base + pageURL);
        await settled(page);
        before = await sum(page);
        shown = pageURL;
      }
      const ctl = page.locator(`details.pattern [data-pattern-key="${k}"]`);
      if (await ctl.count() !== 1) { check(false, `${k}: the mixer has no control for it`); continue; }
      // Repaint the same state once before the baseline: a first paint
      // differs from later ones by antialiasing rounding alone, which
      // the exact checksum would read as this key's effect (or its
      // absence on the way back).
      if (pat.choices[k]) await ctl.getByRole("button", { name: String(pat.defaults[k]), exact: true }).click();
      else await ctl.locator('input[type="range"]').fill(String(pat.defaults[k]));
      await settled(page);
      before = await sum(page);
      const v = VALUE[k] ?? (pat.choices[k] ? pat.choices[k].find((x) => x !== String(pat.defaults[k])) : String(pat.range[k][1]));
      if (pat.choices[k]) await ctl.getByRole("button", { name: v, exact: true }).click();
      else await ctl.locator('input[type="range"]').fill(v);
      await settled(page);
      check(new RegExp(`pattern=${name}(, \\w+=[^,}]+)*, ${k}=${v}`).test(await code()), `${k}=${v} set by the control is not in the line: ${await code()}`);
      check(await sum(page) !== before, `${k}=${v} set by the control does not change the sheet (the worker drops it?)`);
      // Back to the default, for the next key to be compared with the same page.
      if (pat.choices[k]) await ctl.getByRole("button", { name: String(pat.defaults[k]), exact: true }).click();
      else await ctl.locator('input[type="range"]').fill(String(pat.defaults[k]));
      await settled(page);
      check(await sum(page) === before, `${k} back at its default does not restore the sheet`);
      const url = await browser.newPage({ viewport: { width: 1500, height: 1000 } });
      watch(url);
      await url.goto(`${base}?layout=left&pattern=${name}${QUERY[k] ? "&" + QUERY[k] : ""}&${k}=${v}`);
      await settled(url);
      check(new RegExp(`${k}=${v}`).test(await url.locator(".controls pre code").textContent()), `?${k}=${v} does not open the mixer on it`);
      await url.close();
    }
  } finally {
    if (browser) await browser.close();
    server.kill();
  }
}

if (failures) { console.error(`${failures} failure(s)`); process.exit(1); }
console.log(`pattern-keys: ok (${pat.keys.join(", ")})`);
