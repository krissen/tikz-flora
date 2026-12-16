// The class test for the mixer's effective state (src/lib/state.js): over
// a matrix of raw choices (Geometry always with its pattern), the page the setup line alone describes is the
// page the worker job paints, and no key shows() hides on the effective
// page reaches either. The line keeps the theme's layout plus its stage
// keys where the job carries the painted layout; growth and stage are
// theme keys the job does not carry, so they are checked as such.
//
//   node site/tests/state-matrix.mjs
//
// It runs in `just test-site`.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { effectiveState } from "../src/lib/state.js";
import { setupLine, jobFromState } from "../src/lib/setup.js";
import { shows } from "../src/lib/visibility.js";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const catalog = JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8"));
const meta = {
  kinds: catalog.mix.flatMap((g) => g.kinds.map((k) => [k.key, k.label, k.about, k.default])),
  ornaments: catalog.ornaments.map((s) => ({ kinds: s.kinds.map((k) => [k.key, k.label, k.default]) })),
  parts: catalog.parts.map((p) => [p.key, p.default]),
  colourways: Object.fromEntries(catalog.colourways.map((c) => [c.name, c.inks])),
  catalog,
};
const data = { patterns: catalog.patterns };
const kindDefaults = Object.fromEntries(meta.kinds.map(([k, , , d]) => [k, d]));
const ornDefaults = Object.fromEntries(catalog.ornaments.flatMap((s) => s.kinds.map((k) => [k.key, k.default])));
const partDefaults = Object.fromEntries(meta.parts);
const patKeys = catalog.pattern_keys.map((k) => k.key);
const TITLE_LAYOUTS = new Set(["flank", "wreath", "bouquet", "scrollwork", "title"]);

let failures = 0;
const check = (c, m) => { if (!c) { failures++; console.error("FAIL: " + m); } };
const canonical = (v) => Array.isArray(v)
  ? "[" + v.map(canonical).join(",") + "]"
  : v && typeof v === "object"
    ? "{" + Object.entries(v).sort(([a], [b]) => a.localeCompare(b)).map(([k, x]) => JSON.stringify(k) + ":" + canonical(x)).join(",") + "}"
    : JSON.stringify(v);

// Split "a=1, b={x=2, y=3}, c=3" at its top level.
function splitTop(s) {
  const out = [];
  let depth = 0, cur = "";
  for (const ch of s) {
    if (ch === "{") depth++;
    if (ch === "}") depth--;
    if (ch === "," && depth === 0) { out.push(cur); cur = ""; } else cur += ch;
  }
  if (cur.trim()) out.push(cur);
  return out;
}
function parseParts(s) {
  const out = {};
  for (const part of splitTop(s ?? "")) {
    const i = part.indexOf("=");
    if (i < 0) continue;
    const k = part.slice(0, i).trim(), v = part.slice(i + 1).trim();
    out[k] = v.startsWith("{") ? parseParts(v.slice(1, -1)) : v;
  }
  return out;
}
const GROUPED = new Set(["mix", "ornaments", "palette", "patternpalette", "giltlook"]);
function settingsOf(map) {
  const out = {};
  for (const [k, v] of Object.entries(map)) {
    if (GROUPED.has(k)) { if (Object.keys(v).length) out[k] = Object.fromEntries(Object.entries(v).map(([k2, v2]) => [k2, String(v2)])); }
    else if (k === "stage" || k === "growth" || k.startsWith("stage ") || k.startsWith("growth ")) { /* theme keys, checked apart */ }
    else out[k] = v;
  }
  return out;
}
const lineSettings = (line) => settingsOf(parseParts(line.replace(/^\\florasetup\{/, "").replace(/\}$/, "")));

function jobSettings(job, eff) {
  const out = { layout: eff.layout, seed: String(job.seed) };
  const mixDiff = {};
  for (const [k, v] of Object.entries(job.mix)) if (k !== "density" && String(v) !== String(kindDefaults[k])) mixDiff[k] = String(v);
  if (Object.keys(mixDiff).length) out.mix = mixDiff;
  if (String(job.mix.density) !== String(kindDefaults.density)) out.density = String(job.mix.density);
  const ornDiff = {};
  for (const [k, v] of Object.entries(job.ornaments)) if (String(v) !== String(ornDefaults[k])) ornDiff[k] = String(v);
  if (Object.keys(ornDiff).length) out.ornaments = ornDiff;
  const colours = parseParts(job.colours);
  if (colours.colourway) out.colourway = colours.colourway;
  if (colours.palette) out.palette = colours.palette;
  if (colours.patternpalette) out.patternpalette = colours.patternpalette;
  if (job.spin && Object.values(job.palette).includes("random")) out.spin = String(job.spin);
  const g = catalog.gilt;
  if (job.gilt !== g.default) out.gilt = job.gilt;
  if (job.gilt !== "vector") {
    if (job.giltenv !== g.env) out.giltenv = job.giltenv;
    const look = parseParts(job.giltlook);
    if (Object.keys(look).length) out.giltlook = look;
  }
  if (job.pattern) Object.assign(out, parseParts(job.pattern));
  if (eff.paintedLayout === "perimeter") {
    if (String(job.band.width) !== "12") out.perimeterwidth = String(job.band.width);
    if (eff.pageFlora) {
      if (job.band.flora !== "vine") out.perimeterflora = job.band.flora;
      if (job.band.density !== "dense") out.perimeterdensity = job.band.density;
    }
  }
  if (job.backdrop !== "light") out.backdrop = job.backdrop;
  return out;
}

// Every raw choice differs from its default somewhere, so a key the
// effective state should drop is visible if it leaks into line or job.
function makeRaw(over = {}) {
  const mix = {};
  for (const [k, , , d] of meta.kinds) mix[k] = d === 0 ? 2 : 0;
  mix.density = 1.4;
  const ornaments = {};
  for (const [k, d] of Object.entries(ornDefaults)) ornaments[k] = d === 5 ? 0 : 5;
  return {
    project: "article", expression: "flora", layout: "left", backdrop: "light", seed: 11,
    mix, ornaments,
    palette: Object.fromEntries(Object.keys(partDefaults).map((k) => [k, k === "hero" ? "hoteison" : "momiji"])),
    spin: 0, gilt: "raster", giltenv: "mirror", giltlook: { grain: 0 },
    band: { width: 28, flora: "pinwheel", density: "open" },
    stage: { mode: "off", width: 80, margin: 20 }, growth: { mode: "timed", duration: 9, fps: 25 },
    way: "ember",
    pattern: {
      name: "kikko", edge: "cell", hero: "rosette", outer: "margin", scale: 1.5, saturation: 1,
      finish: "lines", bands: "line", bandwidth: 2, ground: "panel", ends: "whole", panels: "off",
      starfill: "split", gapfill: "paper", alternate: "rows", glint: "on", herogilding: "on",
      deviant: "on", stray: "on", lighten: 0.3, joint: "frame", cellcolour: "single",
      roles: { band: "gold", core: "paper" },
    },
    ...over,
  };
}

let states = 0;
function assertState(raw, label) {
  states++;
  const eff = effectiveState(raw, meta);
  const line = setupLine(eff, meta);
  const job = jobFromState(eff, meta);
  const where = `${label} ${JSON.stringify({ p: raw.project, x: raw.expression, l: raw.layout, pat: raw.pattern?.name, hero: raw.pattern?.hero, st: raw.stage?.mode, way: raw.way })}`;
  // The painted layout counts the stage, on Beamer content layouts only.
  const stagedWant = raw.project === "beamer" && raw.stage.mode !== "off" && !TITLE_LAYOUTS.has(raw.layout);
  check(eff.staged === stagedWant && eff.paintedLayout === (stagedWant ? raw.stage.mode : raw.layout),
    `${where}: painted layout ${eff.paintedLayout} (staged ${eff.staged})`);
  check(job.layout === eff.paintedLayout, `${where}: job layout ${job.layout}, painted ${eff.paintedLayout}`);
  // Line and job describe the same page.
  const ls = lineSettings(line), js = jobSettings(job, eff);
  check(canonical(ls) === canonical(js), `${where}: line and job differ\n  line ${canonical(ls)}\n  job  ${canonical(js)}\n  ${line}`);
  // The line keeps the theme's layout and stage where the job paints the side.
  check(ls.layout === raw.layout, `${where}: line layout ${ls.layout}, theme layout ${raw.layout}`);
  const lineMap = parseParts(line.replace(/^\\florasetup\{/, "").replace(/\}$/, ""));
  check(("stage" in lineMap) === (raw.project === "beamer" && raw.stage.mode !== "off" && !TITLE_LAYOUTS.has(raw.layout)),
    `${where}: stage on the line is ${lineMap.stage}, stage choice ${raw.stage.mode} on ${raw.project}/${raw.layout}`);
  // Which page it is: Geometry always has a pattern (kikko when none is
  // named yet), Flora never paints the retained one.
  const wantPattern = raw.expression === "geometry";
  check(eff.isPattern === wantPattern && eff.patternName === (wantPattern ? (raw.pattern.name || "kikko") : ""),
    `${where}: active pattern "${eff.patternName}", want pattern page ${wantPattern}`);
  if (eff.pageFlora) {
    check(!("pattern" in ls) && job.pattern === "", `${where}: a flora page carries a pattern`);
    check(shows("mix", eff.ctx, data) && shows("palette", eff.ctx, data) && shows("gilt", eff.ctx, data),
      `${where}: flora controls hidden on a flora page`);
    check("mix" in ls, `${where}: the flora settings are not on the line`);
  } else {
    check(ls.pattern === eff.patternName && job.pattern.startsWith(`pattern=${eff.patternName}`),
      `${where}: the pattern is not in line and job`);
    check(!("mix" in ls) && !("palette" in ls) && !("gilt" in ls), `${where}: flora settings on a pattern page's line`);
  }
  // No hidden key reaches line or job.
  for (const k of patKeys) {
    if (k in ls) check(shows(k, eff.ctx, data), `${where}: hidden pattern key ${k}=${ls[k]} is on the line`);
  }
  for (const k of ["mix", "palette", "gilt", "giltenv", "giltlook", "perimeterwidth", "perimeterflora", "perimeterdensity", "spin"]) {
    if (k in ls) check(shows(k, eff.ctx, data), `${where}: hidden key ${k} is on the line`);
  }
  for (const k of ["ornaments"]) {
    if (k in ls) check(shows(k, eff.ctx, data), `${where}: hidden key ${k} is on the line`);
  }
  return { eff, line, job, ls, js };
}

for (const project of ["article", "book", "beamer"])
  for (const expression of ["flora", "geometry"])
    for (const name of ["kikko"])
      for (const layout of ["left", "perimeter", "title"])
        for (const mode of ["off", "right"])
          for (const hero of ["none", "rosette"])
            for (const way of ["ember", "original"]) {
              const raw = makeRaw({
                project, expression, layout, way,
                stage: { mode, width: 80, margin: 20 },
                pattern: { ...makeRaw().pattern, name, hero },
              });
              assertState(raw, "matrix");
            }

// Groups are patterns too.
assertState(makeRaw({ expression: "geometry", pattern: { ...makeRaw().pattern, name: "japanese" } }), "group");

// The guilloche edge opens saturation, lighten and finish on the patterns
// whose fills bypass them (the band is painted in the role colours).
for (const name of ["truchet", "celtic_knot", "overlapping_circles", "asanoha"]) {
  const r = assertState(makeRaw({
    expression: "geometry",
    pattern: { ...makeRaw().pattern, name, edge: "guilloche", hero: "none" },
  }), "guilloche edge");
  check(r.ls.saturation !== undefined, `guilloche edge on ${name}: saturation was dropped`);
}

// Nonsense numerics never reach the line or the job: an emptied seed
// falls back, unknown giltlook keys and out-of-range values drop.
{
  const r = assertState(makeRaw({ seed: null, giltlook: { bogus: 1, grain: 99, horizon: 0.2 } }), "nonsense numerics");
  check(r.eff.seed === 11 && /seed=11/.test(r.line), `an emptied seed reached the line: ${r.line}`);
  check(!/bogus|grain/.test(r.line) && r.eff.giltlook.horizon === 0.2, `an unknown giltlook entry reached the line: ${r.line}`);
}

// A click sequence forth and back: every step's line and job agree, and
// the raw choices come back when the user returns to them.
{
  const raw = makeRaw({ pattern: { ...makeRaw().pattern, name: "asanoha", finish: "lacquer" } });
  let r = assertState(raw, "sequence start (flora, pattern retained)");
  check(r.eff.pageFlora && r.ls.finish === undefined, "sequence start: flora page carries the retained pattern's finish");
  check(raw.pattern.finish === "lacquer", "sequence start: the raw finish choice was rewritten");
  raw.expression = "geometry";
  r = assertState(raw, "sequence geometry (pattern page)");
  check(r.ls.finish === "lacquer", `sequence geometry: finish=lacquer not on the line: ${r.line}`);
  raw.pattern.name = "kikko";
  r = assertState(raw, "sequence pattern without lacquer");
  check(!("finish" in r.ls) || r.ls.finish !== "lacquer", `sequence: finish=lacquer reached a pattern that does not take it: ${r.line}`);
  check(raw.pattern.finish === "lacquer", "sequence: switching pattern rewrote the raw finish");
  raw.pattern.name = "asanoha";
  r = assertState(raw, "sequence back to the lacquer pattern");
  check(r.ls.finish === "lacquer", `sequence back: the retained finish did not return: ${r.line}`);
  raw.layout = "perimeter";
  r = assertState(raw, "sequence perimeter");
  check(r.ls.perimeterwidth === "28" && !("perimeterflora" in r.ls), `sequence perimeter: band keys wrong: ${r.line}`);
  raw.expression = "flora";
  r = assertState(raw, "sequence flora on perimeter");
  check(r.ls.perimeterflora === "pinwheel", `sequence flora perimeter: band flora missing: ${r.line}`);
  raw.expression = "geometry";
  raw.project = "beamer";
  raw.stage = { mode: "right", width: 80, margin: 20 };
  r = assertState(raw, "sequence staged perimeter");
  check(r.eff.paintedLayout === "right" && shows("hero", r.eff.ctx, data),
    "sequence staged perimeter: the hero is not offered on the painted side page");
  check(r.job.band.width === 12 && !("perimeterwidth" in r.ls), `sequence staged perimeter: the band width leaked: ${r.line}`);
  raw.layout = "title";
  r = assertState(raw, "sequence title layout with stage set");
  check(r.eff.paintedLayout === "title", "sequence title: the stage repainted a title layout");
  check(!/stage=/.test(r.line), `sequence title: stage written on a title layout: ${r.line}`);
  raw.project = "article";
  r = assertState(raw, "sequence article with stage still set");
  check(r.eff.paintedLayout === "title" && r.eff.staged === false, "sequence article: the stage staged a non-Beamer page");
  raw.pattern.name = "kikko";
  raw.expression = "geometry";
  r = assertState(raw, "sequence geometry without a pattern name cleared");
  check(r.eff.isPattern, "sequence: geometry with a name is not a pattern page");
  raw.pattern.name = "";
  r = assertState(raw, "sequence geometry with no pattern named");
  check(r.eff.isPattern && r.eff.patternName === "kikko" && r.ls.pattern === "kikko",
    `sequence geometry unnamed: the safe fallback pattern is missing: ${r.line}`);
}

if (failures) { console.error(`${failures} failure(s)`); process.exit(1); }
console.log(`state matrix: ok (${states} states, line and job agree)`);
